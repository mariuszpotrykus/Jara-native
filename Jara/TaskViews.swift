import SwiftUI

extension TaskPriority {
    var color: Color { switch self { case .low: return .secondary; case .normal: return .mint; case .high: return .orange; case .urgent: return .red } }
}
struct TasksView: View {
    @EnvironmentObject var s: JaraStore
    @State private var query = ""
    @State private var filters = TaskFilters(status: .open)
    @AppStorage("JaraShowCompleted") private var showCompleted = false
    @State private var initializedStatus = false
    @State private var showCalendar = false
    @State private var deleteIDs: Set<UUID> = []
    @State private var confirmDelete = false
    @State private var bulkDelete = false
    @AppStorage("JaraTaskSort") private var sortRaw = TaskSort.priority.rawValue
    @State private var showFilters = false
    @State private var editor: TaskEditorItem?
    @State private var photoImport = false
    private var sort: TaskSort { TaskSort(rawValue: sortRaw) ?? .priority }
    private var activeFilters: TaskFilters {
        if s.todayOnly { return TaskFilters(status: .open, due: .today) }
        return filters
    }
    private var meetings: [Meeting] { s.data.meetings ?? [] }
    private var items: [Todo] { TaskListLogic.visible(s.data.tasks, meetings: meetings, query: query, filters: activeFilters, sort: sort, now: s.priorityClock) }
    private func reset() { filters = TaskFilters(status: showCompleted ? .all : .open); s.todayOnly = false; query = "" }
    var body: some View {
        List {
            Section {
                HStack {
                    summary("Otwarte", s.data.tasks.filter { !$0.done }.count, .mint)
                    Spacer()
                    summary("Pilne", s.data.tasks.filter { !$0.done && $0.urgency(now: s.priorityClock) == .urgent }.count, .red)
                    Spacer()
                    summary("Zaległe", s.data.tasks.filter { TaskListLogic.overdue($0, now: Date(), calendar: .current) }.count, .orange)
                }.padding(.vertical, 4)
                Picker("Widok", selection: Binding(get: { activeFilters.status }, set: { value in s.todayOnly = false; filters.status = value; showCompleted = value == .all })) {
                    Text("Otwarte").tag(TaskStatusFilter.open)
                    Text("Wykonane").tag(TaskStatusFilter.done)
                    Text("Wszystkie").tag(TaskStatusFilter.all)
                }.pickerStyle(.segmented)
                HStack {
                    Button { showCalendar = true } label: { Label("Kalendarz", systemImage: "calendar") }.buttonStyle(.borderless)
                    Spacer()
                    if s.data.tasks.contains(where: { $0.done }) {
                        Button(role: .destructive) { deleteIDs = Set(s.data.tasks.filter { $0.done }.map(\.id)); bulkDelete = true; confirmDelete = true } label: { Label("Usuń wykonane", systemImage: "trash") }.buttonStyle(.borderless)
                    }
                }
                HStack {
                    Button { if s.todayOnly { filters = activeFilters; s.todayOnly = false }; showFilters = true } label: { Label("Filtry (\(activeFilters.count))", systemImage: "line.3.horizontal.decrease.circle") }.buttonStyle(.borderless)
                    Spacer()
                    Menu { ForEach(TaskSort.allCases) { option in Button { sortRaw = option.rawValue } label: { if sort == option { Label(option.rawValue, systemImage: "checkmark") } else { Text(option.rawValue) } } } } label: { Label("Sortuj", systemImage: "arrow.up.arrow.down") }
                }
                if activeFilters.count > 0 || !query.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(filterDescription).font(.caption).foregroundStyle(.secondary)
                        Button("Wyczyść filtry i wyszukiwanie", action: reset).font(.caption).buttonStyle(.borderless)
                    }
                }
                Text("\(items.count) z \(s.data.tasks.count) zadań · \(sort.rawValue)").font(.caption).foregroundStyle(.secondary)
            }
            Section("Lista zadań") {
                if items.isEmpty { Text(s.data.tasks.isEmpty ? "Brak zadań. Dodaj pierwsze przyciskiem +." : "Brak zadań spełniających filtry.").foregroundStyle(.secondary) }
                ForEach(items) { t in
                    HStack(alignment: .top, spacing: 12) {
                        Button { s.toggle(t) } label: { Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(t.done ? Color.mint : Color.secondary) }.buttonStyle(.borderless).accessibilityLabel(t.done ? "Oznacz jako otwarte" : "Oznacz jako wykonane")
                        Button { editor = TaskEditorItem(task: t) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(t.title).font(.body).strikethrough(t.done).foregroundStyle(t.done ? Color.secondary : Color.primary)
                                HStack(spacing: 8) {
                                    Label(t.urgencyLabel(now: s.priorityClock), systemImage: "flag.fill").foregroundStyle(t.urgency(now: s.priorityClock).color)
                                    Text(TaskListLogic.source(t, meetings: meetings).label).foregroundStyle(.secondary)
                                }.font(.caption)
                                if !t.done && !ProjectManagementLogic.blockers(t, in: s.data.tasks).isEmpty { Label("Zablokowane", systemImage: "lock.fill").font(.caption).foregroundStyle(.orange) }
                                if let steps = t.checklist, !steps.isEmpty { Label("\(steps.filter(\.done).count)/\(steps.count) kroków", systemImage: "checklist").font(.caption).foregroundStyle(.secondary) }
                                if let rule = t.repeatRule { Label(rule.label, systemImage: "repeat").font(.caption).foregroundStyle(.secondary) }
                                if let owner = t.owner { Label(owner, systemImage: "person").font(.caption).foregroundStyle(.secondary) }
                                if t.isWaiting { Label("Oczekuję" + (CommandCenterLogic.needsFollowUp(t, now: s.priorityClock) ? " · czas się upomnieć" : ""), systemImage: "hourglass").font(.caption).foregroundStyle(.orange) }
                                if let name = CommandCenterLogic.projectName(t.projectID, in: s.data.projects ?? []) { Label(name, systemImage: "folder").font(.caption).foregroundStyle(.secondary) }
                                if let end = t.deadline(), !t.done { Text(TaskListLogic.remainingLabel(until: end, now: s.priorityClock)).font(.caption).foregroundStyle(.secondary) }
                                if let due = t.due {
                                    let late = TaskListLogic.overdue(t, now: Date(), calendar: .current)
                                    Label((late ? "Zaległe · " : "") + due.formatted(date: .abbreviated, time: t.dateOnly == true ? .omitted : .shortened), systemImage: "calendar").font(.caption).foregroundStyle(late ? Color.orange : Color.secondary)
                                } else { Text("Bez terminu").font(.caption).foregroundStyle(.secondary) }
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.borderless)
                        Menu {
                            ForEach(TaskPriority.allCases) { p in
                                Button { if var current = s.data.tasks.first(where: { $0.id == t.id }) { current.priority = p; Task { await s.updateTask(current) } } } label: { if t.basePriority == p { Label(p.label, systemImage: "checkmark") } else { Text(p.label) } }
                            }
                            Button("Edytuj zadanie") { editor = TaskEditorItem(task: t) }
                            Button("Usuń zadanie", role: .destructive) { requestDelete(t) }
                        } label: { Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(.secondary) }.accessibilityLabel("Priorytet i edycja")
                    }.padding(.vertical, 4)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) { Button(role: .destructive) { requestDelete(t) } label: { Label("Usuń", systemImage: "trash") }; Button { editor = TaskEditorItem(task: t) } label: { Label("Edytuj", systemImage: "pencil") }.tint(.blue) }
                }
            }
        }.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Szukaj zadań")
        .navigationTitle("Zadania")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button { s.readTasks(today: s.todayOnly, selection: items) } label: { Image(systemName: "speaker.wave.2") }.disabled(s.recording || s.busy).accessibilityLabel("Odczytaj zadania") }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { query = ""; filters = TaskFilters(status: showCompleted ? .all : .open); s.todayOnly.toggle() } label: { Image(systemName: s.todayOnly ? "calendar.circle.fill" : "calendar.circle") }.accessibilityLabel(s.todayOnly ? "Pokaż wszystkie" : "Pokaż dzisiejsze")
                Button { s.tab = 0; Task { await s.start(voice: true) } } label: { Image(systemName: "mic.fill") }.disabled(s.busy || s.recording).accessibilityLabel("Polecenie głosowe")
                Menu {
                    Button { editor = TaskEditorItem(task: nil) } label: { Label("Wpisz ręcznie", systemImage: "pencil") }
                    Button { s.tab = 0; Task { await s.start(voice: true) } } label: { Label("Polecenie głosowe", systemImage: "mic") }.disabled(s.busy || s.recording)
                    Button { photoImport = true } label: { Label("Zdjęcia, zrzuty lub tekst", systemImage: "camera") }.disabled(s.busy || s.recording)
                } label: { Image(systemName: "plus") }.accessibilityLabel("Nowe zadanie")
            }
        }
        .sheet(isPresented: $showCalendar) { NavigationStack { TaskCalendarView() }.environmentObject(s) }
        .confirmationDialog(bulkDelete ? "Usunąć wszystkie wykonane zadania?" : "Usunąć zadanie?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(bulkDelete ? "Usuń wykonane (\(deleteIDs.count))" : "Usuń", role: .destructive) { s.deleteTasks(ids: deleteIDs, completedOnly: bulkDelete); deleteIDs = [] }
            Button("Anuluj", role: .cancel) { deleteIDs = [] }
        } message: { Text("Usunięcie jest trwałe. Opisy spotkań pozostaną, ale zadania znikną z listy i kalendarza.") }
        .sheet(isPresented: $photoImport) { PhotoTaskView().environmentObject(s) }
        .sheet(isPresented: $showFilters) { TaskFilterView(filters: $filters) }
        .sheet(item: $editor) { item in TaskEditorView(task: item.task).environmentObject(s) }
        .onAppear { if !initializedStatus { initializedStatus = true; if showCompleted { filters.status = .all } } }
        .onChange(of: filters.status) { _, value in showCompleted = value == .all }
        .onChange(of: s.todayOnly) { _, value in if value { query = ""; filters = TaskFilters(status: .open) } }
        .onChange(of: s.taskFilterReset) { _, _ in query = ""; filters = TaskFilters(status: .open) }
    }
    private func requestDelete(_ t: Todo) { deleteIDs = [t.id]; bulkDelete = false; confirmDelete = true
    }
    private var filterDescription: String {
        var names: [String] = []
        if activeFilters.status != .all { names.append(activeFilters.status.rawValue) }
        if activeFilters.due != .all { names.append(activeFilters.due.rawValue) }
        if let p = activeFilters.priority { names.append(p.label) }
        if let source = activeFilters.source { names.append(source.label) }
        return names.isEmpty ? "Wyszukiwanie tekstowe" : names.joined(separator: " · ")
    }
    private func summary(_ name: String, _ count: Int, _ color: Color) -> some View {
        VStack(alignment: .leading) { Text("\(count)").font(.title2.bold()).foregroundStyle(color); Text(name).font(.caption).foregroundStyle(.secondary) }
    }
}
private struct TaskFilterView: View {
    @Binding var filters: TaskFilters
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Filtruj zadania") {
                    Picker("Status", selection: $filters.status) { ForEach(TaskStatusFilter.allCases) { Text($0.rawValue).tag($0) } }
                    Picker("Termin", selection: $filters.due) { ForEach(TaskDueFilter.allCases) { Text($0.rawValue).tag($0) } }
                    Picker("Priorytet", selection: $filters.priority) { Text("Wszystkie").tag(nil as TaskPriority?); ForEach(TaskPriority.allCases) { Text($0.label).tag(Optional($0)) } }
                    Picker("Źródło", selection: $filters.source) { Text("Wszystkie").tag(nil as TaskSource?); ForEach(TaskSource.allCases) { Text($0.label).tag(Optional($0)) } }
                }
                Section { Text("Filtry działają łącznie. Zaległe obejmują tylko niewykonane zadania po terminie; dzień bez godziny staje się zaległy następnego dnia.").font(.caption).foregroundStyle(.secondary); Button("Wyczyść wszystkie filtry") { filters = TaskFilters() } }
            }.navigationTitle("Filtry").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } } }
        }
    }
}
struct TaskEditorItem: Identifiable { let id = UUID(); let task: Todo? }
struct TaskEditorView: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    let task: Todo?
    @State private var title: String
    @State private var priority: TaskPriority
    @State private var leadText: String
    @State private var mode: DueMode
    @State private var due: Date
    @State private var owner: String
    @State private var waiting: Bool
    @State private var followEnabled: Bool
    @State private var followUp: Date
    @State private var projectID: UUID?
    @State private var repeatRule: TaskRepeat?
    @State private var done: Bool
    @State private var saving = false
    private enum DueMode: String, CaseIterable, Identifiable { case none = "Bez terminu", day = "Tylko dzień", timed = "Dzień i godzina"; var id: String { rawValue } }
    init(task: Todo?, suggestedDay: Date? = nil, suggestedProject: UUID? = nil) {
        self.task = task
        _title = State(initialValue: task?.title ?? "")
        _priority = State(initialValue: task?.basePriority ?? .normal)
        _leadText = State(initialValue: task?.leadHours.map { String(format: "%g", $0) } ?? "")
        _mode = State(initialValue: task == nil && suggestedDay != nil ? .day : (task?.due == nil ? .none : (task?.dateOnly == true ? .day : .timed)))
        _due = State(initialValue: task?.due ?? suggestedDay.map { TaskListLogic.combine(day: $0, time: Date().addingTimeInterval(3600)) } ?? Date().addingTimeInterval(3600))
        _repeatRule = State(initialValue: task?.repeatRule)
        _done = State(initialValue: task?.done ?? false)
        _owner = State(initialValue: task?.owner ?? "")
        _waiting = State(initialValue: task?.waitingSince != nil)
        _followEnabled = State(initialValue: task?.followUp != nil)
        _followUp = State(initialValue: task?.followUp ?? Date().addingTimeInterval(86400))
        _projectID = State(initialValue: task?.projectID ?? suggestedProject)
    }
    private var leadValue: Double? {
        let text = leadText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        return text.isEmpty ? 0 : Double(text)
    }
    private var leadValid: Bool { guard let value = leadValue else { return false }; return value.isFinite && (0...720).contains(value) }
    var body: some View {
        NavigationStack {
            Form {
                Section("Zadanie") {
                    TextField("Co masz zrobić?", text: $title, axis: .vertical)
                    Picker("Priorytet bazowy", selection: $priority) { ForEach(TaskPriority.allCases) { Text($0.label).tag($0) } }
                    if task != nil { Toggle("Wykonane", isOn: $done) }
                }
                if let origin = task?.photoOrigin { Section("Źródło zadania") { NavigationLink { PhotoOriginView(origin: origin).environmentObject(s) } label: { Label(origin.files.isEmpty ? "Otwórz tekst" : "Otwórz zdjęcia i tekst", systemImage: "photo.on.rectangle") } } }
                if let task { Section("Zarządzanie zadaniem") { NavigationLink { TaskManagementView(id: task.id) } label: { Label("Checklisty, zależności i czas pracy", systemImage: "checklist") } } }
                if let task { Section("Aktualizacje") { NavigationLink("Historia i notatki") { NotesView(taskID: task.id) } } }
                Section("Odpowiedzialność i projekt") {
                    TextField("Osoba / dostawca (opcjonalnie)", text: $owner)
                    Toggle("Oczekuję na odpowiedź lub wykonanie", isOn: $waiting)
                    if waiting {
                        if let since = task?.waitingSince { Text("Oczekujesz od \(since.formatted(date: .abbreviated, time: .shortened))").font(.caption) }
                        Toggle("Przypomnij o sprawdzeniu", isOn: $followEnabled)
                        if followEnabled { DatePicker("Kiedy się upomnieć", selection: $followUp) }
                        if followEnabled && followUp <= Date() { Text("Termin kontroli minął. Sprawa pojawi się na pulpicie.").font(.caption).foregroundStyle(.orange) }
                    }
                    Picker("Projekt", selection: $projectID) {
                        Text("Bez projektu").tag(nil as UUID?)
                        ForEach((s.data.projects ?? []).filter { !$0.archived || $0.id == projectID }) { Text($0.title).tag(Optional($0.id)) }
                    }
                }
                Section("Termin realizacji") {
                    Picker("Rodzaj terminu", selection: $mode) { ForEach(DueMode.allCases) { Text($0.rawValue).tag($0) } }
                    if mode != .none {
                        DatePicker("Wybierz dzień", selection: Binding(get: { due }, set: { due = TaskListLogic.combine(day: $0, time: due) }), displayedComponents: .date)
                            .datePickerStyle(.graphical)
                        if mode == .timed {
                            DatePicker("Do godziny", selection: Binding(get: { due }, set: { due = TaskListLogic.combine(day: due, time: $0) }), displayedComponents: .hourAndMinute)
                                .datePickerStyle(.compact)
                        }
                        Text(due.formatted(date: .complete, time: mode == .timed ? .shortened : .omitted)).font(.subheadline.bold())
                        Text(TaskListLogic.remainingLabel(until: mode == .day ? (Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: due)) ?? due) : due, now: s.priorityClock)).font(.caption).foregroundStyle(.secondary)
                    }
                    if mode == .day { Text("Dzień bez godziny oznacza koniec dnia i nie ustawia powiadomienia.").font(.caption).foregroundStyle(.secondary) }
                    if mode == .timed && due <= Date() { Text("Termin minął — przypomnienie nie zostanie ustawione.").font(.caption).foregroundStyle(.orange) }
                }
                if mode != .none {
                    Section("Powtarzanie") {
                        Picker("Cykl", selection: $repeatRule) {
                            Text("Jednorazowe").tag(nil as TaskRepeat?)
                            ForEach(TaskRepeat.allCases) { rule in Text(rule.label).tag(Optional(rule)) }
                        }
                        Text("Po wykonaniu powstanie kolejny termin. Pominięte wystąpienia nie są odtwarzane. Dni robocze oznaczają poniedziałek–piątek bez świąt.").font(.caption).foregroundStyle(.secondary)
                        if task?.nextOccurrenceID != nil { Text("Następne wystąpienie już utworzono.").font(.caption) }
                    }
                }
                Section("Czas potrzebny na wykonanie (opcjonalnie)") {
                    HStack {
                        TextField("np. 72", text: $leadText).keyboardType(.decimalPad)
                        Text("godz.").foregroundStyle(.secondary)
                    }
                    HStack {
                        ForEach([1, 3, 7], id: \.self) { days in
                            Button("\(days) d.") { leadText = String(days * 24) }.buttonStyle(.bordered)
                        }
                        Spacer()
                        Button("Wyczyść") { leadText = "" }.buttonStyle(.borderless)
                    }
                    Text("Nie musisz tego wpisywać. JARA sama wylicza pozostały czas z terminu. Ta wartość pozwala dodatkowo podnieść priorytet, gdy brakuje czasu na wykonanie.").font(.caption).foregroundStyle(.secondary)
                    if !leadValid { Text("Wpisz liczbę godzin od 0 do 720.").font(.caption).foregroundStyle(.red) }
                }

            }.disabled(saving).navigationTitle(task == nil ? "Nowe zadanie" : "Edytuj zadanie")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz") {
                    saving = true
                    Task { @MainActor in
                        defer { saving = false }
                        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        let date: Date? = mode == .none ? nil : (mode == .day ? Calendar.current.startOfDay(for: due) : TaskListLogic.combine(day: due, time: due))
                        let leadHours = leadValue ?? 0
                        let assigned = CommandCenterLogic.cleanOwner(owner)
                        let since = waiting ? (task?.waitingSince ?? Date()) : nil
                        let follow = waiting && followEnabled ? followUp : nil
                        if var edited = task {
                            edited.title = name; edited.priority = priority; edited.due = date; edited.dateOnly = mode == .day; edited.done = done; edited.leadHours = leadHours > 0 ? leadHours : nil
                            edited.owner = assigned; edited.waitingSince = since; edited.followUp = follow; edited.projectID = projectID
                            edited.repeatRule = date == nil ? nil : repeatRule
                            if date != task?.due || repeatRule != task?.repeatRule { edited.repeatAnchorDay = nil }
                            if await s.updateTask(edited) { dismiss() }
                        } else if await s.addTask(name, due: date, dateOnly: mode == .day, priority: priority, leadHours: leadHours > 0 ? leadHours : nil, owner: assigned, waitingSince: since, followUp: follow, projectID: projectID, repeatRule: repeatRule) != nil { dismiss() }
                    }
                }.disabled(saving || !leadValid || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }.interactiveDismissDisabled(saving)
    }
}
