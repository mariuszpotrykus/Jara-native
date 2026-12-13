import SwiftUI

struct CommandCenterView: View {
    @EnvironmentObject var s: JaraStore
    @State private var editor: TaskEditorItem?
    @State private var voiceNote = false
    @State private var quickNote: PersonalNote?
    private var open: [Todo] { CommandCenterLogic.sortedOpen(s.data.tasks, now: s.priorityClock) }
    private var focus: [Todo] { CommandCenterLogic.focus(s.data.tasks, now: s.priorityClock) }
    private var waiting: [Todo] { CommandCenterLogic.waiting(s.data.tasks) }
    private var upcoming: [PlannedMeeting] { CommandCenterLogic.upcoming(s.data.plannedMeetings ?? [], now: s.priorityClock) }
    var body: some View {
        List {
            Section {
                Text(s.priorityClock.formatted(date: .complete, time: .omitted)).foregroundStyle(.secondary)
                HStack {
                    metric("Pilne", open.filter { $0.urgencyRank(now: s.priorityClock) >= 3 }.count, .red)
                    Spacer()
                    metric("Otwarte", open.count, .mint)
                    Spacer()
                    metric("Oczekuję", waiting.count, .orange)
                }
                if let first = focus.first { Label("Zacznij od: \(first.title)", systemImage: "sparkles").font(.headline) }
                else if let first = open.first(where: { !$0.isWaiting && ProjectManagementLogic.blockers($0, in: s.data.tasks).isEmpty }) { Label("Następne zadanie: \(first.title)", systemImage: "sparkles") }
                else { Text("Brak otwartych zadań do podjęcia.").foregroundStyle(.secondary) }
                Button { s.speak(briefing) } label: { Label("Wprowadź mnie w dzisiejszy dzień", systemImage: "speaker.wave.2") }.disabled(s.recording || s.busy)
            }
            Section("Szybkie działania") {
                Button { quickNote = PersonalNote() } label: { Label("Szybka notatka", systemImage: "note.text.badge.plus") }
                Button { voiceNote = true } label: { Label("Notatka głosowa", systemImage: "mic.badge.plus") }
                NavigationLink { AppleCalendarView() } label: { Label("Dodaj do kalendarza Apple", systemImage: "calendar.badge.plus") }
            }
            Section("Aktywna asystentka") {
                NavigationLink { ActiveAssistantView() } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Plan dnia i zagrożone terminy", systemImage: "calendar.badge.exclamationmark")
                        Text("\(ActiveAssistantLogic.risks(s.data.tasks, now: s.priorityClock).count) pilnych spraw · przypomnienia i kontrola odpowiedzi").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Osobista asystentka") {
                NavigationLink { PersonalAssistantView() } label: { Label("Wykonaj polecenie", systemImage: "sparkles") }
                NavigationLink { AssistantPreparationView() } label: { Label("Przygotuj mnie do spotkań", systemImage: "person.2") }
                NavigationLink { AssistantReportsView() } label: { Label("Raport dnia i tygodnia", systemImage: "chart.bar") }
            }
            Section("Nagrywanie i czat") {
                NavigationLink { RecordView() } label: {
                    Label(s.recording ? (s.microphoneLive ? "Nagrywanie trwa – otwórz" : s.recordingStatus) : "Nagrywaj / polecenie głosowe", systemImage: s.recording ? "waveform" : "mic.fill").foregroundStyle(s.recording ? Color.red : Color.primary)
                }
                if s.recording { Button("Zakończ i transkrybuj") { Task { await s.stopAndAnalyze() } }.disabled(s.busy) }
                NavigationLink { JaraChatView() } label: { Label("Porozmawiaj z Jarą", systemImage: "bubble.left.and.bubble.right") }
            }
            if s.storageBlocked || !s.recoveryStatus.isEmpty { Section("Bezpieczeństwo") { NavigationLink { BackupView() } label: { Text(s.storageBlocked ? "Zapis zablokowany – kopia danych" : s.recoveryStatus).foregroundStyle(.orange) } } }
            Section("Najważniejsze dzisiaj") {
                if focus.isEmpty { Text("Brak pilnych zadań lub terminów na dziś.").foregroundStyle(.secondary) }
                ForEach(focus.prefix(8)) { t in Button { editor = TaskEditorItem(task: t) } label: { CommandTaskRow(task: t) }.buttonStyle(.plain) }
                Button("Wszystkie zadania") { s.todayOnly = false; s.taskFilterReset += 1; s.tab = 2 }
            }
            Section("Oczekuję na") {
                ForEach(waiting.prefix(4)) { t in Button { editor = TaskEditorItem(task: t) } label: { CommandTaskRow(task: t) }.buttonStyle(.plain) }
                NavigationLink { WaitingTasksView() } label: { Text("Kontrola odpowiedzi (\(waiting.count))") }
            }
            Section("Nadchodzące spotkania") {
                if upcoming.isEmpty { Text("Brak zaplanowanych spotkań.").foregroundStyle(.secondary) }
                ForEach(upcoming.prefix(3)) { m in
                    NavigationLink { NotesView(meetingID: m.id) } label: {
                        VStack(alignment: .leading) { Text(m.title); Text(m.date.formatted()); Text("\((s.data.personalNotes ?? []).filter { $0.meetingID == m.id && !$0.archived && !$0.discussed }.count) tematów do omówienia") .foregroundStyle(.mint) }.font(.subheadline)
                    }
                }
                NavigationLink("Plan spotkań") { PlannedMeetingsView() }
            }
            Section("Organizacja") {
                NavigationLink { MemoryView() } label: { Label("Pamięć JARY", systemImage: "magnifyingglass") }
                NavigationLink { ProjectsView() } label: { Label("Projekty", systemImage: "folder") }
                NavigationLink { NotesView() } label: { Label("Moje notatki", systemImage: "note.text") }
            }
        }.navigationTitle("Centrum dowodzenia").sheet(isPresented: $voiceNote) { QuickVoiceNoteView() }.sheet(item: $quickNote) { NoteEditor(note: $0) }.sheet(item: $editor) { TaskEditorView(task: $0.task) }
    }
    private func metric(_ title: String, _ count: Int, _ color: Color) -> some View {
        VStack(alignment: .leading) { Text("\(count)").font(.title.bold()).foregroundStyle(color); Text(title).font(.caption) }
    }
    private var briefing: String {
        "Masz \(open.count) otwartych zadań, w tym \(focus.count) ważnych na dziś i \(waiting.count) oczekujących. " + focus.prefix(5).map(\.title).joined(separator: ". ") + ". Do sprawdzenia odpowiedzi: \(waiting.filter { CommandCenterLogic.needsFollowUp($0, now: s.priorityClock) }.count). " + (upcoming.first.map { "Najbliższe spotkanie: \($0.title), \($0.date.formatted())." } ?? "Brak nadchodzących spotkań.")
    }
}
struct CommandTaskRow: View {
    @EnvironmentObject var s: JaraStore
    let task: Todo
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(task.title).foregroundStyle(Color.primary).strikethrough(task.done)
            Text(task.done ? "Wykonane" : task.urgencyLabel(now: s.priorityClock)).font(.caption).foregroundStyle(task.done ? Color.secondary : task.urgency(now: s.priorityClock).color)
            if let owner = task.owner { Label(owner, systemImage: "person").font(.caption) }
            if let since = task.waitingSince, task.isWaiting { Text("Oczekujesz od \(since.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary) }
            if let follow = task.followUp, task.isWaiting { Label((CommandCenterLogic.needsFollowUp(task, now: s.priorityClock) ? "Sprawdź teraz · " : "Kontrola · ") + follow.formatted(date: .abbreviated, time: .shortened), systemImage: "bell").font(.caption).foregroundStyle(.orange) }
            if let due = task.due { Text(due.formatted(date: .abbreviated, time: task.dateOnly == true ? .omitted : .shortened)).font(.caption).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}
struct WaitingTasksView: View {
    @EnvironmentObject var s: JaraStore
    @State private var editor: TaskEditorItem?
    @State private var query = ""
    var body: some View {
        List {
            let tasks = CommandCenterLogic.waiting(s.data.tasks).filter { query.isEmpty || ($0.title + " " + ($0.owner ?? "")).localizedCaseInsensitiveContains(query) }
            if tasks.isEmpty { Text("Brak oczekujących spraw.").foregroundStyle(.secondary) }
            ForEach(tasks) { t in
                Button { editor = TaskEditorItem(task: t) } label: { CommandTaskRow(task: t) }.buttonStyle(.plain)
                    .swipeActions(allowsFullSwipe: false) {
                        Button { if var current = s.data.tasks.first(where: { $0.id == t.id }) { current.waitingSince = nil; current.followUp = nil; Task { await s.updateTask(current) } } } label: { Label("Odpowiedź", systemImage: "checkmark") }.tint(.mint)
                    }
            }
        }.navigationTitle("Oczekuję na").searchable(text: $query).sheet(item: $editor) { TaskEditorView(task: $0.task) }
    }
}
struct ProjectsView: View {
    @EnvironmentObject var s: JaraStore
    @State private var editor: WorkProject?
    @State private var archived = false
    var body: some View {
        List {
            Toggle("Archiwum", isOn: $archived)
            ForEach((s.data.projects ?? []).filter { $0.archived == archived }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }) { p in
                NavigationLink { ProjectDetailView(id: p.id) } label: {
                    let progress = CommandCenterLogic.progress(s.data.tasks, projectID: p.id)
                    VStack(alignment: .leading, spacing: 8) {
                        Label(p.title, systemImage: "folder.fill").font(.headline)
                        ProgressView(value: Double(progress.done), total: Double(max(1, progress.total)))
                        Text("\(progress.done) / \(progress.total) wykonanych zadań").font(.caption).foregroundStyle(.secondary)
                    }
                }.swipeActions { Button("Edytuj") { editor = p }.tint(.mint) }
            }
        }.navigationTitle("Projekty").toolbar { Button { editor = WorkProject() } label: { Image(systemName: "plus") } }.sheet(item: $editor) { ProjectEditor(project: $0) }
    }
}
struct ProjectEditor: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    @State var project: WorkProject
    var body: some View {
        NavigationStack {
            Form { TextField("Nazwa", text: $project.title); TextField("Opis", text: $project.details, axis: .vertical); Toggle("Archiwizuj", isOn: $project.archived) }
                .navigationTitle("Projekt").toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Zapisz") {
                        let old = s.data.projects
                        var list = old ?? []; project.title = project.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let i = list.firstIndex(where: { $0.id == project.id }) { list[i] = project } else { list.append(project) }
                        s.data.projects = list
                        do { try s.persist(); dismiss() } catch { s.data.projects = old; s.message = "Nie zapisano projektu: \(error.localizedDescription)" }
                    }.disabled(project.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
                }
        }
    }
}
struct ProjectDetailView: View {
    @EnvironmentObject var s: JaraStore
    let id: UUID
    @State private var task: TaskEditorItem?
    @State private var note: PersonalNote?
    @State private var meeting: PlannedMeeting?
    @State private var projectEditor: WorkProject?
    var body: some View {
        List {
            if let p = s.data.projects?.first(where: { $0.id == id }) {
                Section { if !p.details.isEmpty { Text(p.details) }; Button("Edytuj projekt") { projectEditor = p } }
            }
            Section("Zarządzanie projektem") {
                NavigationLink { ProjectBoardView(projectID: id) } label: { Label("Tablica Kanban", systemImage: "rectangle.split.3x1") }
                NavigationLink { ProjectTimelineView(projectID: id) } label: { Label("Oś czasu (Gantt)", systemImage: "chart.bar.xaxis") }
                NavigationLink { ProjectReportView(projectID: id) } label: { Label("Raport i następne działania", systemImage: "chart.bar") }
            }
            Section("Zadania") {
                ForEach(TaskListLogic.visible(s.data.tasks.filter { $0.projectID == id }, now: s.priorityClock)) { t in Button { task = TaskEditorItem(task: t) } label: { CommandTaskRow(task: t) }.buttonStyle(.plain) }
                Button("Dodaj zadanie") { task = TaskEditorItem(task: nil) }
            }
            Section("Notatki") {
                ForEach((s.data.personalNotes ?? []).filter { $0.projectID == id && !$0.archived }) { n in Button(n.title.isEmpty ? n.text : n.title) { note = n } }
                Button("Dodaj notatkę") { note = PersonalNote(projectID: id) }
            }
            Section("Odbyte spotkania") {
                ForEach((s.data.meetings ?? []).filter { $0.projectID == id }.sorted { $0.date > $1.date }) { m in
                    NavigationLink { MeetingDetailView(id: m.id) } label: { VStack(alignment: .leading) { Text(m.title); Text(m.date.formatted()).font(.caption) } }
                }
            }
            Section("Plan spotkań") {
                ForEach((s.data.plannedMeetings ?? []).filter { $0.projectID == id }.sorted { $0.date < $1.date }) { m in NavigationLink { NotesView(meetingID: m.id) } label: { VStack(alignment: .leading) { Text(m.title); Text(m.date.formatted()).font(.caption) } } }
                Button("Zaplanuj spotkanie") { meeting = PlannedMeeting(projectID: id) }
            }
        }.navigationTitle(s.data.projects?.first(where: { $0.id == id })?.title ?? "Projekt")
            .sheet(item: $task) { TaskEditorView(task: $0.task, suggestedProject: id) }
            .sheet(item: $note) { NoteEditor(note: $0) }
            .sheet(item: $meeting) { PlannedMeetingEditor(meeting: $0) }
            .sheet(item: $projectEditor) { ProjectEditor(project: $0) }
    }
}
