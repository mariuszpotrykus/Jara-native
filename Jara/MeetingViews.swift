import SwiftUI
import UIKit

struct MeetingImportView: View {
    @EnvironmentObject var s: JaraStore
    @EnvironmentObject var ai: ChatGPTConnection
    let id: UUID
    @State private var includeTasks = false
    @State private var input = ""
    @State private var result: MeetingResult?
    @State private var drafts: [MeetingDraft] = []
    @State private var error = ""
    @State private var saving = false
    @State private var copied = false
    @State private var showExisting = false
    @Environment(\.openURL) private var openURL
    var body: some View {
        Form {
            if let c = s.data.conversations.first(where: { $0.id == id }) {
                Section("1. Przekaż tekst do ChatGPT") {
                    Text(c.date.formatted(date: .long, time: .shortened)).font(.caption)
                    Toggle("Dołącz zapisane zadania", isOn: $includeTasks)
                    Text("Opcjonalnie przekaż listę otwartych i wykonanych zadań, aby ChatGPT mógł wykryć powtórzenia. Przekazujesz tekst rozmowy do zewnętrznej usługi; upewnij się, że masz zgodę i uprawnienia.").font(.caption).foregroundStyle(.secondary)
                    let export = MeetingAnalysis.export(c, tasks: s.data.tasks, includeTasks: includeTasks)
                    DirectAIButton(prompt: export, onResult: { raw in
                        do { let r = try MeetingAnalysis.parse(raw, conversation: id); let d = try MeetingAnalysis.proposals(r, tasks: s.data.tasks, transcript: c.text); input = raw; drafts = d; result = r; error = "" }
                        catch { input = raw; result = nil; drafts = []; self.error = error.localizedDescription }
                    }, onError: { error = $0 })
                    ShareLink(item: export) { Label("Przekaż tekst do analizy do ChatGPT", systemImage: "square.and.arrow.up") }
                    Button { UIPasteboard.general.string = export; copied = true } label: { Label(copied ? "Skopiowano instrukcję i tekst" : "Kopiuj tekst i instrukcję", systemImage: "doc.on.doc") }
                    Button { if let url = URL(string: "https://chatgpt.com/") { openURL(url) } } label: { Label("Otwórz ChatGPT", systemImage: "arrow.up.right.square") }
                    Text("Jeżeli ChatGPT nie pojawia się w menu udostępniania, skopiuj tekst, otwórz ChatGPT i wklej wiadomość. Skopiuj odpowiedź JSON z ChatGPT i wróć tutaj.").font(.footnote)
                }.disabled(s.recording || s.busy || saving)
                Section("2. Wklej wynik analizy") {
                    TextEditor(text: Binding(get: { input }, set: { input = $0; result = nil; drafts = []; error = "" })).frame(minHeight: 140).font(.system(.caption, design: .monospaced))
                    Button("Wklej ze schowka") { input = UIPasteboard.general.string ?? ""; result = nil; drafts = []; error = "" }
                    Button("Sprawdź analizę") {
                        do { let r = try MeetingAnalysis.parse(input, conversation: id); drafts = try MeetingAnalysis.proposals(r, tasks: s.data.tasks, transcript: c.text); result = r; error = "" }
                        catch { result = nil; drafts = []; self.error = error.localizedDescription }
                    }.disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                }.disabled(saving || ai.busy)
                if let r = result {
                    Section("3. Opis spotkania") {
                        Text(r.title).font(.headline); Text(r.summary).textSelection(.enabled)
                        ForEach(Array(r.decisions.enumerated()), id: \.offset) { _, text in Label(text, systemImage: "checkmark.circle") }
                        ForEach(Array(r.notes.enumerated()), id: \.offset) { _, text in Label(text, systemImage: "note.text") }
                    }
                    Section("Zapisane zadania (\(s.data.tasks.count))") {
                        DisclosureGroup("Porównaj z listą zadań", isExpanded: $showExisting) {
                            ForEach(s.data.tasks) { t in
                                VStack(alignment: .leading) { Text(t.title); Text((t.done ? "Wykonane" : "Otwarte") + " · " + t.effectivePriority.label).font(.caption); if let due = t.due { Text(due.formatted(date: .abbreviated, time: t.dateOnly == true ? .omitted : .shortened)).font(.caption) } }
                            }
                        }
                    }
                    Section("Proponowane zadania (\(drafts.count))") {
                        Text("Zadania innych osób i niepewne pozostają domyślnie odznaczone. Powiązane zadania nie są tworzone ponownie ani zmieniane automatycznie.").font(.caption)
                        if drafts.isEmpty { Text("Brak nowych propozycji. Możesz zapisać sam opis spotkania.") }
                        ForEach($drafts) { $d in
                            VStack(alignment: .leading, spacing: 9) {
                                if let linked = d.existingID, let t = s.data.tasks.first(where: { $0.id == linked }) {
                                    Label(t.done ? "Istniejące – wykonane" : "Istniejące – otwarte", systemImage: "link").foregroundStyle(.mint)
                                    Text(t.title).font(.caption)
                                    if let due = t.due { Text("Zapisany termin: " + due.formatted(date: .abbreviated, time: t.dateOnly == true ? .omitted : .shortened)).font(.caption) }
                                    Button("To inne zadanie – odłącz", role: .none) { d.existingID = nil; d.selected = false }.font(.caption)
                                } else { Toggle("Dodaj do moich zadań", isOn: $d.selected) }
                                TextField("Tytuł", text: $d.title, axis: .vertical)
                                Picker("Priorytet", selection: $d.priority) { ForEach(TaskPriority.allCases) { p in Text(p.label).tag(p) } }.disabled(d.existingID != nil)
                                Text("Odpowiedzialny: " + (d.owner ?? "Nieustalony")).font(.caption)
                                Toggle("Termin", isOn: Binding(get: { d.due != nil }, set: { v in d.due = v ? Date().addingTimeInterval(3600) : nil; d.dateOnly = false }))
                                if d.due != nil {
                                    Toggle("Tylko dzień (bez przypomnienia)", isOn: $d.dateOnly)
                                    DatePicker("Termin", selection: Binding(get: { d.due ?? Date() }, set: { d.due = $0 }), displayedComponents: d.dateOnly ? [.date] : [.date, .hourAndMinute])
                                }
                                Text(d.context).font(.subheadline)
                                Text("Źródło: „\(d.evidence)”").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                if !MeetingAnalysis.evidenceMatches(d.evidence, transcript: c.text) { Label("Nie znaleziono dokładnego cytatu w transkrypcji. Sprawdź propozycję.", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                            }.padding(.vertical, 4)
                        }
                    }.disabled(saving || ai.busy)
                    Section {
                        if s.data.meetings?.contains(where: { $0.id == id }) == true { Text("Zapis zastąpi opis tego samego spotkania. Istniejące zadania pozostaną na liście.").font(.caption) }
                        Button(saving ? "Zapisywanie…" : "Zapisz spotkanie i zatwierdzone zadania (\(drafts.filter { $0.selected && $0.existingID == nil }.count))") {
                            saving = true
                            Task { @MainActor in
                                defer { saving = false }
                                do { try await s.commitMeeting(result: r, drafts: drafts, conversation: c); result = nil; drafts = []; input = ""; s.tab = 4 }
                                catch { self.error = error.localizedDescription }
                            }
                        }.disabled(saving || ai.busy || s.busy || s.recording || drafts.contains { TaskParser.clean($0.title).isEmpty })
                        if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption) }
                    }
                }
            } else { Text("Nie znaleziono rozmowy.") }
        }.navigationTitle("Analiza ChatGPT").navigationBarTitleDisplayMode(.inline)
    }
}

struct MeetingsView: View {
    @EnvironmentObject var s: JaraStore
    @State private var query = ""
    var body: some View {
        let meetings = (s.data.meetings ?? []).sorted { $0.date > $1.date }.filter { $0.matches(query) }
        List {
            NavigationLink("Przyszłe spotkania i tematy") { PlannedMeetingsView() }
            if meetings.isEmpty { Text(query.isEmpty ? "Nie masz zapisanych spotkań. Otwórz rozmowę i przekaż jej tekst do ChatGPT." : "Brak wyników wyszukiwania.").foregroundStyle(.secondary) }
            ForEach(meetings) { m in
                NavigationLink { MeetingDetailView(id: m.id) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(m.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.mint)
                        Text(m.title).font(.headline)
                        Text(m.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                        Text("Zadania: \(m.tasks.filter { $0.taskID != nil }.count) powiązanych · \(m.tasks.count) propozycji").font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 4)
                }
            }
        }.searchable(text: $query, prompt: "Szukaj w spotkaniach").navigationTitle("Spotkania")
    }
}
struct MeetingDetailView: View {
    @EnvironmentObject var s: JaraStore
    let id: UUID
    var body: some View {
        if let m = s.data.meetings?.first(where: { $0.id == id }) {
            Form {
                Section("Spotkanie") { Text(m.title).font(.title2.bold()); Text(m.date.formatted(date: .long, time: .shortened)); Text(m.summary).textSelection(.enabled) }
                if !m.decisions.isEmpty { Section("Ustalenia i decyzje") { ForEach(Array(m.decisions.enumerated()), id: \.offset) { _, text in Text(text).textSelection(.enabled) } } }
                if !m.notes.isEmpty { Section("Notatki i wątpliwości") { ForEach(Array(m.notes.enumerated()), id: \.offset) { _, text in Text(text).textSelection(.enabled) } } }
                Section("Zadania ze spotkania") {
                    if m.tasks.isEmpty { Text("Brak zadań.") }
                    ForEach(m.tasks) { t in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t.title).font(.headline)
                            if let taskID = t.taskID {
                                if let current = s.data.tasks.first(where: { $0.id == taskID }) { Label(current.done ? "Wykonane" : "Otwarte", systemImage: current.done ? "checkmark.circle.fill" : "circle").foregroundStyle(.mint) }
                                else { Text("Usunięte z listy zadań").font(.caption) }
                            } else { Text(t.status).font(.caption).foregroundStyle(.secondary) }
                            Text("Odpowiedzialny: " + (t.owner ?? "Nieustalony")).font(.caption)
                            if let due = t.due { Text(due.formatted(date: .abbreviated, time: t.dateOnly ? .omitted : .shortened)).font(.caption) }
                            Text(t.context); Text("Źródło: „\(t.evidence)”").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                }
                if s.data.conversations.contains(where: { $0.id == id }) { Section("Źródło") { NavigationLink("Otwórz nagranie i transkrypcję") { ConversationView(id: id) } } }
            }.navigationTitle("Szczegóły spotkania").navigationBarTitleDisplayMode(.inline)
        } else { Text("Nie znaleziono spotkania.") }
    }
}
