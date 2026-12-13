import SwiftUI

struct ActiveAssistantView: View {
    @EnvironmentObject var s: JaraStore
    @State private var editor: TaskEditorItem?
    @State private var showSettings = false
    private var plan: DayPlan { ActiveAssistantLogic.plan(s.data, now: s.priorityClock) }
    private var risks: [Todo] { ActiveAssistantLogic.risks(s.data.tasks, now: s.priorityClock) }
    private var followups: [Todo] { CommandCenterLogic.waiting(s.data.tasks).filter { CommandCenterLogic.needsFollowUp($0, now: s.priorityClock) } }
    private var conflicts: [DeadlineConflict] { ActiveAssistantLogic.conflicts(s.data, now: s.priorityClock) }
    var body: some View {
        List {
            Section {
                Button { showSettings = true } label: { Label("Poranne i popołudniowe przypomnienia", systemImage: "bell.badge") }
                Button { s.speak(briefing) } label: { Label("Odczytaj plan dnia", systemImage: "speaker.wave.2") }.disabled(s.recording || s.busy)
                NavigationLink { AssistantReportsView() } label: { Label("Podsumuj dzień", systemImage: "chart.bar") }
            }
            Section("Zagrożone terminy") {
                if risks.isEmpty { Text("Brak pilnych spraw.").foregroundStyle(.secondary) }
                ForEach(risks) { taskButton($0) }
            }
            Section("Czas upomnieć się o odpowiedź") {
                if followups.isEmpty { Text("Brak zaległych kontroli odpowiedzi.").foregroundStyle(.secondary) }
                ForEach(followups) { taskButton($0) }
            }
            Section("Proponowany plan dnia") {
                Text("Plan od 08:00 do \((s.data.dailyBrief ?? DailyBriefSettings()).workEndHour):00. Gdy nie podano lead time, przyjmuję 30 min na zadanie; rezerwuję 30 min na spotkanie. To propozycja, nie zmiana terminów.").font(.caption).foregroundStyle(.secondary)
                if plan.items.isEmpty { Text("Brak zadań mieszczących się w planie.").foregroundStyle(.secondary) }
                ForEach(plan.items) { item in
                    Button { editor = TaskEditorItem(task: item.task) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(item.start.formatted(date: .omitted, time: .shortened)) – \(item.end.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.mint)
                            Text(item.task.title).foregroundStyle(.primary)
                            if item.estimated { Text("Szacunkowy czas: 30 min").font(.caption).foregroundStyle(.secondary) }
                        }
                    }.buttonStyle(.plain)
                }
                ForEach(plan.meetings) { meeting in
                    NavigationLink { NotesView(meetingID: meeting.id) } label: { Label("\(meeting.date.formatted(date: .omitted, time: .shortened)) · \(meeting.title)", systemImage: "calendar") }
                }
            }
            if !plan.unscheduled.isEmpty {
                Section("Nie zmieściły się w planie") { ForEach(plan.unscheduled) { taskButton($0) } }
            }
            Section("Zbieżne terminy") {
                if conflicts.isEmpty { Text("Brak wykrytych identycznych godzin terminów i spotkań.").foregroundStyle(.secondary) }
                ForEach(conflicts) { conflict in
                    VStack(alignment: .leading, spacing: 5) {
                        Label(conflict.date.formatted(), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        ForEach(Array(conflict.titles.enumerated()), id: \.offset) { entry in Text(entry.element).font(.subheadline) }
                    }
                }
                Text("Zbieżna godzina nie zawsze oznacza konflikt. Nie znamy rzeczywistej długości spotkań.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Przygotowanie do spotkań") {
                ForEach(CommandCenterLogic.upcoming(s.data.plannedMeetings ?? [], now: s.priorityClock).prefix(3)) { meeting in
                    NavigationLink { NotesView(meetingID: meeting.id) } label: {
                        VStack(alignment: .leading) {
                            Text(meeting.title); Text(meeting.date.formatted()).font(.caption)
                            Text("\((s.data.personalNotes ?? []).filter { $0.meetingID == meeting.id && !$0.archived && !$0.discussed }.count) otwartych tematów").font(.caption).foregroundStyle(.mint)
                        }
                    }
                    Button { s.speak(AssistantLogic.preparation(meeting, data: s.data, now: s.priorityClock)) } label: { Label("Odczytaj przygotowanie", systemImage: "speaker.wave.2") }.disabled(s.busy || s.recording)
                }
            }
        }.navigationTitle("Aktywna asystentka")
            .sheet(item: $editor) { TaskEditorView(task: $0.task) }
            .sheet(isPresented: $showSettings) { DailyBriefSettingsView(settings: s.data.dailyBrief ?? DailyBriefSettings()) }
    }
    private func taskButton(_ task: Todo) -> some View {
        Button { editor = TaskEditorItem(task: task) } label: { CommandTaskRow(task: task) }.buttonStyle(.plain)
    }
    private var briefing: String {
        let current = plan
        return "Plan dnia. Zagrożone sprawy: \(risks.count). Zaległe kontrole odpowiedzi: \(followups.count). " + current.items.map { "\($0.start.formatted(date: .omitted, time: .shortened)): \($0.task.title)." }.joined(separator: " ") + " Spotkania: " + current.meetings.map { "\($0.date.formatted(date: .omitted, time: .shortened)): \($0.title)." }.joined(separator: " ") + " Poza planem: \(current.unscheduled.count) zadań."
    }
}
struct DailyBriefSettingsView: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    @State var settings: DailyBriefSettings
    @State private var saving = false
    @State private var savedWithoutReminder = false
    private func time(_ morning: Bool) -> Binding<Date> {
        Binding(get: {
            let hour = morning ? settings.morningHour : settings.afternoonHour
            let minute = morning ? settings.morningMinute : settings.afternoonMinute
            return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let components = Calendar.current.dateComponents([.hour,.minute], from: date)
            if morning { settings.morningHour = components.hour ?? 8; settings.morningMinute = components.minute ?? 0 }
            else { settings.afternoonHour = components.hour ?? 15; settings.afternoonMinute = components.minute ?? 30 }
        })
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Powiadomienia lokalne") {
                    Toggle("Poranny plan dnia", isOn: $settings.morning)
                    if settings.morning { DatePicker("Godzina", selection: time(true), displayedComponents: .hourAndMinute) }
                    Toggle("Popołudniowe podsumowanie", isOn: $settings.afternoon)
                    if settings.afternoon { DatePicker("Godzina", selection: time(false), displayedComponents: .hourAndMinute) }
                    Toggle("Tylko poniedziałek–piątek", isOn: $settings.weekdaysOnly)
                    Text("Powiadomienia nie zawierają danych służbowych. Aktualny raport jest obliczany po otwarciu aplikacji, nie w tle. Święta nie są wyłączane.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Plan dnia") {
                    Picker("Koniec pracy", selection: $settings.workEndHour) { ForEach(9...23, id: \.self) { Text("\($0):00").tag($0) } }
                }
                if savedWithoutReminder { Text("Nie udało się ustawić wszystkich powiadomień. Sprawdź uprawnienia i komunikat JARY.").foregroundStyle(.orange) }
            }.disabled(saving).navigationTitle("Rytm dnia")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() }.disabled(saving) }
                    ToolbarItem(placement: .confirmationAction) { Button("Zapisz") {
                        saving = true
                        Task { @MainActor in
                            defer { saving = false }
                            if await s.saveDailyBrief(settings) { dismiss() } else { savedWithoutReminder = true }
                        }
                    }.disabled(saving || !settings.valid) }
                }
        }.interactiveDismissDisabled(saving)
    }
}
