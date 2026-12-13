import SwiftUI

struct MemoryView: View {
    @EnvironmentObject var s: JaraStore
    @State private var query = ""
    @State private var kind: MemoryKind?
    @State private var person: String?
    @State private var docs: [MemoryDocument] = []
    @State private var hits: [MemoryHit] = []
    @State private var review: MemoryQuestion?
    @State private var pending: Task<Void, Never>?
    private var people: [String] { Array(Set(docs.flatMap(\.people).filter { !$0.isEmpty })).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending } }
    var body: some View {
        List {
            Section {
                TextField("Np. co ustaliliśmy o magazynie?", text: $query, axis: .vertical).lineLimit(1...4)
                Picker("Rodzaj źródła", selection: $kind) {
                    Text("Wszystkie").tag(nil as MemoryKind?)
                    ForEach(MemoryKind.allCases) { Text($0.label).tag(Optional($0)) }
                }
                Picker("Osoba", selection: $person) {
                    Text("Wszystkie").tag(nil as String?)
                    ForEach(people, id: \.self) { Text($0).tag(Optional($0)) }
                }
                Button { refresh(); review = MemoryQuestion(text: query.trimmingCharacters(in: .whitespacesAndNewlines), hits: Array(hits.prefix(12))) } label: { Label("Zapytaj Jarę na podstawie źródeł", systemImage: "sparkles") }
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hits.isEmpty)
                Text("Wyszukiwanie lokalne, również w archiwum. ChatGPT jest opcjonalny; wybierasz fragmenty przed wysłaniem.").font(.caption).foregroundStyle(.secondary)
            }
            Section(query.isEmpty ? "Ostatnie źródła" : "Znalezione źródła (maks. 60)") {
                if hits.isEmpty { Text("Brak pasujących zapisów. Spróbuj krótszego hasła lub zmień filtry.").foregroundStyle(.secondary) }
                ForEach(hits) { hit in
                    NavigationLink { MemorySourceView(ref: hit.document.ref) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            MemoryDocumentLabel(doc: hit.document)
                            Text(hit.excerpt).lineLimit(3).font(.subheadline)
                        }
                    }
                }
            }
        }.navigationTitle("Pamięć JARY")
        .onAppear { docs = MemoryLogic.documents(s.data); refresh() }
        .onChange(of: query) { _,_ in scheduleSearch() }
        .onChange(of: kind) { _,_ in refresh() }
        .onChange(of: person) { _,_ in refresh() }
        .onDisappear { pending?.cancel() }
        .sheet(item: $review) { item in NavigationStack { MemoryQuestionView(item: item) } }
    }
    private func refresh() { pending?.cancel(); hits = MemoryLogic.search(docs, query: query, kind: kind, person: person) }
    private func scheduleSearch() {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            hits = MemoryLogic.search(docs, query: query, kind: kind, person: person)
        }
    }
}
struct MemoryQuestion: Identifiable {
    let id = UUID()
    let text: String
    let hits: [MemoryHit]
}
struct MemoryDocumentLabel: View {
    let doc: MemoryDocument
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(doc.title, systemImage: doc.ref.kind.icon).font(.headline)
            Text(doc.ref.kind.label + (doc.date.map { " · " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "")).font(.caption).foregroundStyle(.secondary)
            if !doc.people.isEmpty { Text(Array(Set(doc.people)).sorted().joined(separator: ", ")).font(.caption).foregroundStyle(.mint) }
        }
    }
}
struct MemorySourceView: View {
    @EnvironmentObject var s: JaraStore
    let ref: MemoryRef
    @State private var task: TaskEditorItem?
    @State private var note: PersonalNote?
    private var docs: [MemoryDocument] { MemoryLogic.documents(s.data) }
    var body: some View {
        List {
            if let doc = docs.first(where: { $0.ref == ref }) {
                Section { MemoryDocumentLabel(doc: doc); Text(doc.text).textSelection(.enabled) }
                Section("Oryginał") { original }
                Section("Powiązane zapisy") {
                    let related = MemoryLogic.related(ref, in: docs)
                    if related.isEmpty { Text("Brak zapisanych powiązań.").foregroundStyle(.secondary) }
                    ForEach(related) { other in
                        NavigationLink { MemorySourceView(ref: other.ref) } label: { MemoryDocumentLabel(doc: other) }
                    }
                }
            } else { Text("Źródło zostało usunięte lub nie jest dostępne.") }
        }.navigationTitle("Źródło pamięci").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $task) { TaskEditorView(task: $0.task) }
        .sheet(item: $note) { NoteEditor(note: $0) }
    }
    @ViewBuilder private var original: some View {
        switch ref.kind {
        case .task:
            if let t = s.data.tasks.first(where: { $0.id == ref.uuid }) { Button("Otwórz zadanie") { task = TaskEditorItem(task: t) } }
        case .note:
            if let n = s.data.personalNotes?.first(where: { $0.id == ref.uuid }) { Button("Otwórz notatkę") { note = n } }
        case .meeting: NavigationLink("Otwórz spotkanie") { MeetingDetailView(id: ref.uuid) }
        case .transcript: NavigationLink("Otwórz rozmowę i nagranie") { ConversationView(id: ref.uuid) }
        case .planned: NavigationLink("Otwórz agendę") { NotesView(meetingID: ref.uuid) }
        case .project: NavigationLink("Otwórz projekt") { ProjectDetailView(id: ref.uuid) }
        }
    }
}
struct MemoryQuestionView: View {
    @EnvironmentObject var s: JaraStore
    @EnvironmentObject var ai: ChatGPTConnection
    @Environment(\.dismiss) private var dismiss
    let item: MemoryQuestion
    @State private var selected: Set<String> = []
    @State private var sent: [MemoryHit] = []
    @State private var answer = ""
    @State private var error = ""
    @State private var sending = false
    @State private var confirm = false
    private var chosen: [MemoryHit] { item.hits.filter { selected.contains($0.id) } }
    var body: some View {
        List {
            Section("Pytanie") { Text(item.text).textSelection(.enabled) }
            Section("Fragmenty do wysłania") {
                Text("Zaznacz tylko źródła, które wolno przekazać. Przesyłane są pokazane fragmenty, tytuły, rodzaje i daty, bez nagrań.").font(.caption)
                ForEach(item.hits) { hit in
                    Toggle(isOn: Binding(get: { selected.contains(hit.id) }, set: { value in if value { selected.insert(hit.id) } else { selected.remove(hit.id) } })) {
                        VStack(alignment: .leading, spacing: 5) {
                            MemoryDocumentLabel(doc: hit.document)
                            Text(hit.excerpt).font(.caption).textSelection(.enabled)
                        }
                    }.disabled(sending)
                }
                if ai.permitted && !ai.model.isEmpty {
                    Button("Analizuj wybrane źródła (\(chosen.count))") { confirm = true }.disabled(chosen.isEmpty || sending || ai.busy)
                } else { NavigationLink("Połącz ChatGPT i wybierz model") { ChatGPTSettingsView() } }
                if sending { ProgressView("Analiza źródeł…") }
                if !error.isEmpty { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
            }
            if !answer.isEmpty {
                Section("Odpowiedź JARY") {
                    Text(answer).textSelection(.enabled)
                    Button("Odczytaj odpowiedź") { s.speak(answer) }.disabled(s.recording || s.busy)
                    Text("Odpowiedź AI może się mylić. Numery poniżej wskazują faktycznie przekazane fragmenty, a nie automatycznie zweryfikowane cytaty.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Przekazane źródła") {
                    ForEach(Array(sent.enumerated()), id: \.element.id) { index, hit in
                        NavigationLink { MemorySourceView(ref: hit.document.ref) } label: {
                            VStack(alignment: .leading) { Text("[S\(index + 1)]").font(.caption).foregroundStyle(.mint); MemoryDocumentLabel(doc: hit.document); Text(hit.excerpt).font(.caption) }
                        }
                    }
                }
            }
        }.navigationTitle("Zapytaj pamięć")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() }.disabled(sending) } }
        .interactiveDismissDisabled(sending)
        .confirmationDialog("Przekazać wybrane fragmenty do ChatGPT?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Wyślij") { send() }; Button("Anuluj", role: .cancel) {}
        } message: { Text("Pytanie i \(chosen.count) zaznaczonych fragmentów zostaną przesłane do OpenAI. Mogą zużyć limity Twojego konta.") }
    }
    private func send() {
        guard !chosen.isEmpty, !sending, !ai.busy, ai.permitted else { return }
        let captured = chosen
        let prompt = MemoryLogic.prompt(question: item.text, hits: captured)
        sending = true; error = ""; answer = ""; sent = []
        Task { @MainActor in
            defer { sending = false }
            do { let result = try await ai.ask(prompt); sent = captured; answer = result }
            catch { self.error = error.localizedDescription }
        }
    }
}
