import SwiftUI

struct PersonalAssistantView: View {
    @EnvironmentObject var s: JaraStore
    @EnvironmentObject var ai: ChatGPTConnection
    @State private var input: String
    init(input: String = "") { _input = State(initialValue: input) }
    @State private var targetID: UUID?
    @State private var plan: AssistantPlan?
    @State private var status = ""
    @State private var sending = false
    @State private var applying = false
    @State private var confirmAI = false
    @State private var confirmApply = false
    private var target: Todo? { s.data.tasks.first { $0.id == targetID } }
    var body: some View {
        Form {
            Section("Polecenie") {
                TextField("Co mam zrobić?", text: $input, axis: .vertical).lineLimit(3...8)
                Picker("Istniejące zadanie", selection: $targetID) {
                    Text("Nie wybrano").tag(UUID?.none)
                    ForEach(s.data.tasks) { t in Text(t.title + (t.done ? " (wykonane)" : "")).tag(Optional(t.id)) }
                }
                Button { prepareLocal() } label: { Label("Przygotuj lokalnie", systemImage: "bolt") }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button { confirmAI = true } label: { Label("Poproś ChatGPT o propozycję", systemImage: "sparkles") }
                    .disabled(!ai.permitted || ai.model.isEmpty || ai.busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("Polecenia głosowe: Dzisiaj → Nagrywaj / polecenie głosowe.").font(.caption).foregroundStyle(.secondary)
                Text("Wybierz zadanie przed edycją przez AI. Do ChatGPT przekazywane jest polecenie i nazwa wybranego zadania, nie cała baza.").font(.caption).foregroundStyle(.secondary)
            }
            if sending { ProgressView("Przygotowuję propozycję…") }
            if let plan {
                Section("Sprawdź przed wykonaniem") {
                    Text(plan.label).font(.headline)
                    if let before = plan.before { Text("Dotyczy: \(before.title)") }
                    if let after = plan.after {
                        Text(after.title)
                        if let before = plan.before { Text("Poprzedni termin: " + display(before)).foregroundStyle(.secondary) }
                        Text("Termin po zmianie: " + display(after))
                        Text(after.done ? "Status: wykonane" : after.isWaiting ? "Status: oczekujące" : "Status: otwarte")
                        if let follow = after.followUp, after.isWaiting { Text("Kontrola odpowiedzi: \(follow.formatted())") }
                    }
                    if let note = plan.note { Text(note.text); Text(note.taskID == nil ? "Notatka samodzielna" : "Aktualizacja wybranego zadania").font(.caption) }
                    Button { confirmApply = true } label: { Label("Zatwierdź i wykonaj", systemImage: "checkmark.circle") }.buttonStyle(.borderedProminent)
                    Button("Odrzuć propozycję") { self.plan = nil }
                }
            }
            if !status.isEmpty { Section { Text(status).textSelection(.enabled); Button("Odczytaj odpowiedź") { s.speak(status) } } }
            Section("Przykłady poleceń lokalnych") {
                ForEach(["Dodaj zadanie wycenić procesory jutro o 10", "Zanotuj: sprawdzić obieg dokumentów", "Zakończ zadanie: Wycenić procesory", "Przesuń zadanie: Wycenić procesory | jutro o 12:00", "Oczekuję: Wycenić procesory | jutro o 9:00", "Otrzymano odpowiedź: Wycenić procesory", "Przygotuj mnie do jutrzejszego spotkania", "Raport tygodniowy"], id: \.self) { example in
                    Button(example) { input = example; targetID = nil }.font(.subheadline)
                }
                Text("Przy wybranym zadaniu wystarczy np. „Przesuń jutro o 12:00” lub „Zanotuj: czekam na ofertę”.").font(.caption)
            }
        }.navigationTitle("Asystentka JARA")
            .disabled(sending || applying || s.recording || s.busy || s.storageBlocked || s.backupInProgress)
            .onAppear { if !input.isEmpty && plan == nil && status.isEmpty { prepareLocal() } }
            .onChange(of: input) { _, _ in plan = nil }
            .onChange(of: targetID) { _, _ in plan = nil }
            .confirmationDialog("Przekazać polecenie do ChatGPT?", isPresented: $confirmAI, titleVisibility: .visible) {
                Button("Wyślij polecenie") { prepareAI() }; Button("Anuluj", role: .cancel) {}
            } message: { Text("Wysyłasz tekst polecenia i nazwę wybranego zadania. Model może się pomylić. Nic nie zmieni się bez zatwierdzenia.") }
            .confirmationDialog("Wykonać przedstawioną zmianę?", isPresented: $confirmApply, titleVisibility: .visible) {
                Button("Wykonaj") { apply() }; Button("Anuluj", role: .cancel) {}
            }
            .interactiveDismissDisabled(applying || sending)
    }
    private func display(_ t: Todo) -> String { t.due.map { $0.formatted(date: .abbreviated, time: t.dateOnly == true ? .omitted : .shortened) } ?? "bez terminu" }
    private func prepareLocal() {
        plan = nil; status = ""
        if let answer = AssistantLogic.answer(input, data: s.data, now: Date()) { status = answer; s.speak(answer); return }
        do { plan = try AssistantLogic.local(input, selected: target, tasks: s.data.tasks, now: Date()) }
        catch { status = error.localizedDescription }
    }
    private func prepareAI() {
        guard !sending, !ai.busy else { return }
        let captured = input, selected = target, now = Date()
        sending = true; plan = nil; status = ""
        Task { defer { sending = false }
            do {
                let raw = try await ai.ask(AssistantLogic.prompt(captured, target: selected, now: now))
                let p = try AssistantLogic.decode(raw)
                guard input == captured, targetID == selected?.id else { throw AssistantLogic.fail("Polecenie zmieniono. Przygotuj je ponownie.") }
                if let selected, !AssistantLogic.unchanged(selected, tasks: s.data.tasks) { throw AssistantLogic.fail("Zadanie zmieniło się podczas analizy.") }
                plan = try AssistantLogic.plan(p, target: selected, tasks: s.data.tasks, now: now)
            } catch { status = error.localizedDescription }
        }
    }
    private func apply() {
        guard !applying, let proposed = plan else { return }
        applying = true
        Task { defer { applying = false; plan = nil }
            do {
                try await s.applyAssistant(proposed)
                input = ""; targetID = nil
                status = "Zapisano zmianę."; s.speak("Zapisano zmianę.")
            } catch { status = error.localizedDescription }
        }
    }
}
struct AssistantReportsView: View {
    @EnvironmentObject var s: JaraStore
    @State private var days = 1
    private var report: String { AssistantLogic.report(s.data, now: s.priorityClock, days: days) }
    var body: some View {
        List {
            Picker("Okres", selection: $days) { Text("Dzisiaj").tag(1); Text("Ostatnie 7 dni").tag(7) }.pickerStyle(.segmented)
            Text(report).textSelection(.enabled)
            Button { s.speak(report) } label: { Label("Odczytaj raport", systemImage: "speaker.wave.2") }.disabled(s.recording || s.busy)
            ShareLink(item: report) { Label("Udostępnij raport", systemImage: "square.and.arrow.up") }
            Text("Raport uwzględnia bieżące zapisane zadania; usunięte zadania nie są liczone. Nie przypisuje dat starszym wykonanym zadaniom.").font(.caption).foregroundStyle(.secondary)
        }.navigationTitle("Raport pracy")
    }
}
struct AssistantPreparationView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        List {
            let upcoming = CommandCenterLogic.upcoming(s.data.plannedMeetings ?? [], now: s.priorityClock)
            if upcoming.isEmpty { Text("Brak nadchodzących spotkań.") }
            ForEach(upcoming) { meeting in
                let report = AssistantLogic.preparation(meeting, data: s.data, now: s.priorityClock)
                Section(meeting.title) {
                    Text(report).textSelection(.enabled)
                    Button { s.speak(report) } label: { Label("Przygotuj mnie głosowo", systemImage: "speaker.wave.2") }.disabled(s.recording || s.busy)
                    NavigationLink("Edytuj agendę") { NotesView(meetingID: meeting.id) }
                }
            }
        }.navigationTitle("Przygotuj do spotkań")
    }
}
