import SwiftUI

struct TaskManagementView: View {
    @EnvironmentObject var s: JaraStore
    let id: UUID
    @State private var newStep = ""
    @State private var selected: UUID?
    @State private var error: String?
    @State private var saving = false
    private var current: Todo? { s.data.tasks.first { $0.id == id } }
    private func change(_ edit: (inout Todo) -> Void) {
        guard !saving, var t = current else { return }
        edit(&t); commit(t)
    }
    private func commit(_ t: Todo) {
        guard !saving else { return }; saving = true
        Task { @MainActor in
            if !(await s.updateTask(t, management: true)) { error = "Nie zapisano zmiany. Sprawdź zależności i dostępność zapisu." }
            saving = false
        }
    }
    var body: some View {
        List {
            if let t = current {
                Section("Checklista") {
                    let steps = t.checklist ?? []
                    ProgressView(value: Double(steps.filter(\.done).count), total: Double(max(1, steps.count)))
                    ForEach(steps) { step in
                        Button { change { task in
                            if let i = task.checklist?.firstIndex(where: { $0.id == step.id }) { task.checklist?[i].done.toggle() }
                        } } label: { Label { Text(step.title).strikethrough(step.done) } icon: { Image(systemName: step.done ? "checkmark.circle.fill" : "circle") } }
                            .swipeActions { Button("Usuń", role: .destructive) { change { $0.checklist?.removeAll { $0.id == step.id } } } }
                    }
                    HStack {
                        TextField("Nowy krok", text: $newStep)
                        Button("Dodaj") {
                            let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !title.isEmpty else { return }
                            change { $0.checklist = ($0.checklist ?? []) + [TaskChecklistItem(title: title)] }; newStep = ""
                        }.disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                Section("Zależności – najpierw zakończ") {
                    ForEach(t.prerequisiteIDs ?? [], id: \.self) { dependency in
                        let other = s.data.tasks.first { $0.id == dependency }
                        HStack {
                            Label(other?.title ?? "Usunięte zadanie – wymaga decyzji", systemImage: other?.done == true ? "checkmark.circle" : "lock.fill")
                            Spacer()
                            Button(role: .destructive) { change { $0.prerequisiteIDs?.removeAll { $0 == dependency } } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                        }
                    }
                    Picker("Dodaj zależność", selection: $selected) {
                        Text("Wybierz zadanie").tag(nil as UUID?)
                        ForEach(s.data.tasks.filter { !(t.prerequisiteIDs ?? []).contains($0.id) && ProjectManagementLogic.canAdd($0.id, to: id, in: s.data.tasks) }) { other in Text(other.title).tag(Optional(other.id)) }
                    }
                    Button("Powiąż") { if let selected { change { $0.prerequisiteIDs = ($0.prerequisiteIDs ?? []) + [selected] }; self.selected = nil } }.disabled(selected == nil)
                    Text("Zależności mogą łączyć różne projekty. Usunięty poprzednik pozostaje blokadą do ręcznego usunięcia powiązania.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Planowany start (Gantt)") {
                    Toggle("Własna data rozpoczęcia", isOn: Binding(get: { t.plannedStart != nil }, set: { enabled in change { $0.plannedStart = enabled ? min(Date(), $0.deadline() ?? Date()) : nil } }))
                    if let start = t.plannedStart {
                        DatePicker("Rozpoczęcie", selection: Binding(get: { start }, set: { date in change { $0.plannedStart = min(date, $0.deadline() ?? date) } }))
                    }
                }
                Section("Rejestr czasu pracy") {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(ProjectManagementLogic.duration(ProjectManagementLogic.worked(t, now: context.date))).font(.title2.monospacedDigit())
                    }
                    if (t.workSessions ?? []).contains(where: { $0.end == nil }) {
                        Button { change { task in ProjectManagementLogic.stopTimer(&task, now: Date()) } } label: { Label("Zatrzymaj licznik", systemImage: "stop.circle.fill") }.tint(.orange)
                    } else {
                        Button {
                            if let next = ProjectManagementLogic.startTimer(t, in: s.data.tasks, now: Date()) { commit(next) }
                            else { error = "Zadanie jest zablokowane, oczekujące, wykonane lub trwa już inny licznik." }
                        } label: { Label("Rozpocznij pracę", systemImage: "play.circle.fill") }
                    }
                    ForEach((t.workSessions ?? []).reversed()) { session in
                        VStack(alignment: .leading) {
                            Text(session.start.formatted(date: .abbreviated, time: .shortened))
                            Text(session.end.map { ProjectManagementLogic.duration(session.seconds(at: $0)) } ?? "W toku").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text("Licznik mierzy czas zegarowy także po zamknięciu aplikacji. Zatrzymaj go po pracy.").font(.caption).foregroundStyle(.secondary)
                }
            } else { Text("Zadanie nie istnieje.") }
        }.disabled(saving).navigationTitle("Realizacja zadania")
            .alert("JARA", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }
}
struct ProjectBoardView: View {
    @EnvironmentObject var s: JaraStore
    let projectID: UUID
    @State private var editor: TaskEditorItem?
    @State private var error: String?
    @State private var saving = false
    private func move(_ id: UUID, _ lane: ProjectLane) -> Bool {
        guard !saving, let task = s.data.tasks.first(where: { $0.id == id && $0.projectID == projectID }), let changed = ProjectManagementLogic.move(task, to: lane, in: s.data.tasks, now: Date()) else { error = "Nie można przenieść zadania. Sprawdź blokady."; return false }
        saving = true
        Task { @MainActor in
            if !(await s.updateTask(changed, management: true)) { error = "Nie zapisano zmiany." }; saving = false
        }
        return true
    }
    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(ProjectLane.allCases) { lane in
                    let items = s.data.tasks.filter { $0.projectID == projectID && ProjectManagementLogic.lane($0, in: s.data.tasks) == lane }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(lane.label) · \(items.count)").font(.headline)
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(items) { t in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Button { editor = TaskEditorItem(task: t) } label: { CommandTaskRow(task: t) }.buttonStyle(.plain)
                                        Menu("Przenieś do…") { ForEach(ProjectLane.allCases.filter { $0 != .blocked && $0 != lane }) { destination in Button(destination.label) { _ = move(t.id, destination) } } }
                                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10)).draggable(t.id.uuidString)
                                }
                            }.frame(maxWidth: .infinity)
                        }
                    }.padding(12).frame(width: 260).frame(maxHeight: .infinity, alignment: .top).background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        .dropDestination(for: String.self) { values, _ in
                            guard values.count == 1, let id = UUID(uuidString: values[0]) else { return false }; return move(id, lane)
                        }
                }
            }.padding()
        }.navigationTitle("Kanban").disabled(saving)
            .sheet(item: $editor) { TaskEditorView(task: $0.task) }
            .alert("JARA", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }
}
struct ProjectTimelineView: View {
    @EnvironmentObject var s: JaraStore
    let projectID: UUID
    @State private var editor: TaskEditorItem?
    private var tasks: [Todo] { s.data.tasks.filter { $0.projectID == projectID } }
    private var items: [ProjectTimelineItem] { ProjectManagementLogic.timeline(tasks) }
    var body: some View {
        List {
            Section("Planowana oś czasu") {
                if let first = items.map(\.start).min(), let last = items.map(\.end).max() {
                    let span = max(60, last.timeIntervalSince(first))
                    HStack { Text(first.formatted(date: .abbreviated, time: .omitted)); Spacer(); Text(last.formatted(date: .abbreviated, time: .omitted)) }.font(.caption)
                    ForEach(items) { item in
                        Button { editor = TaskEditorItem(task: item.task) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.task.title).foregroundStyle(.primary)
                                Text(item.start.formatted(date: .abbreviated, time: .shortened) + " – " + item.end.formatted(date: .abbreviated, time: .shortened) + (item.estimated ? " · szacunek" : "")).font(.caption).foregroundStyle(.secondary)
                                GeometryReader { geo in
                                    let offset = max(0, min(1, item.start.timeIntervalSince(first) / span))
                                    let fraction = max(0, min(1 - offset, item.end.timeIntervalSince(item.start) / span))
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.secondary.opacity(0.18))
                                        Capsule().fill(item.task.done ? Color.mint : Color.blue).frame(width: max(2, geo.size.width * CGFloat(fraction))).offset(x: geo.size.width * CGFloat(offset))
                                    }.clipped()
                                }.frame(height: 10)
                            }
                        }.buttonStyle(.plain)
                    }
                } else { Text("Dodaj terminy zadań, aby zbudować oś czasu.") }
                Text("Początek wynika z planowanej daty, lead time lub szacunku 30 min. Oś nie przesuwa terminów automatycznie.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Bez terminu") { ForEach(tasks.filter { $0.due == nil }) { t in Button(t.title) { editor = TaskEditorItem(task: t) } } }
        }.navigationTitle("Gantt").sheet(item: $editor) { TaskEditorView(task: $0.task) }
    }
}
struct ProjectReportView: View {
    @EnvironmentObject var s: JaraStore
    let projectID: UUID
    @State private var editor: TaskEditorItem?
    private var tasks: [Todo] { s.data.tasks.filter { $0.projectID == projectID } }
    private var next: [Todo] { ProjectManagementLogic.nextActions(tasks, all: s.data.tasks, now: s.priorityClock) }
    private var blocked: [Todo] { tasks.filter { ProjectManagementLogic.lane($0, in: s.data.tasks) == .blocked } }
    var body: some View {
        List {
            Section("Postęp projektu") {
                ProgressView(value: Double(tasks.filter(\.done).count), total: Double(max(1, tasks.count)))
                Text("\(tasks.filter(\.done).count) / \(tasks.count) wykonanych")
                Text("Zaległe: \(tasks.filter { !$0.done && ($0.deadline().map { $0 <= s.priorityClock } ?? false) }.count)")
                Text("Czas pracy: " + ProjectManagementLogic.duration(tasks.reduce(0) { $0 + ProjectManagementLogic.worked($1, now: s.priorityClock) }))
            }
            Section("Blokady") {
                if blocked.isEmpty { Text("Brak blokad").foregroundStyle(.secondary) }
                ForEach(blocked) { t in
                    Button { editor = TaskEditorItem(task: t) } label: {
                        VStack(alignment: .leading) {
                            Text(t.title)
                            Text(ProjectManagementLogic.blockers(t, in: s.data.tasks).map { id in s.data.tasks.first { $0.id == id }?.title ?? "Usunięte zadanie" }.joined(separator: ", ")).font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
            Section("Proponowane następne działania") {
                if next.isEmpty { Text("Brak gotowych zadań").foregroundStyle(.secondary) }
                ForEach(next) { t in Button { editor = TaskEditorItem(task: t) } label: { CommandTaskRow(task: t) }.buttonStyle(.plain) }
            }
            Section("Czas według zadań") { ForEach(tasks.filter { !($0.workSessions ?? []).isEmpty }) { t in LabeledContent(t.title, value: ProjectManagementLogic.duration(ProjectManagementLogic.worked(t, now: s.priorityClock))) } }
        }.navigationTitle("Raport projektu").sheet(item: $editor) { TaskEditorView(task: $0.task) }
    }
}
