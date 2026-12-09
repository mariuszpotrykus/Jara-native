import SwiftUI

struct TaskCalendarView: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    @State private var month = Date()
    @State private var selected = Date()
    @State private var status: TaskStatusFilter = .open
    @State private var priority: TaskPriority? = nil
    @State private var query = ""
    @State private var editor: TaskEditorItem?
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; c.locale = Locale(identifier: "pl_PL"); c.firstWeekday = 2; return c }
    private var tasks: [Todo] { TaskListLogic.visible(s.data.tasks, meetings: s.data.meetings ?? [], query: query, filters: TaskFilters(status: status, priority: priority), sort: .due, calendar: calendar) }
    private var grouped: [Date: [Todo]] { WorkspaceLogic.byDay(tasks, calendar: calendar) }
    private var selectedTasks: [Todo] { grouped[calendar.startOfDay(for: selected)] ?? [] }
    private var monthLabel: String { let f = DateFormatter(); f.locale = Locale(identifier: "pl_PL"); f.calendar = calendar; f.dateFormat = "LLLL yyyy"; return f.string(from: month).capitalized }
    private func move(_ step: Int) { if let next = calendar.date(byAdding: .month, value: step, to: WorkspaceLogic.monthStart(month, calendar: calendar)) { month = next; selected = next } }
    var body: some View {
        let dayGroups = grouped
        List {
            Section {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.left").padding(8) }.buttonStyle(.borderless).accessibilityLabel("Poprzedni miesiąc")
                    Spacer(); Text(monthLabel).font(.headline); Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.right").padding(8) }.buttonStyle(.borderless).accessibilityLabel("Następny miesiąc")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 4) {
                    ForEach(["Pn","Wt","Śr","Cz","Pt","So","Nd"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
                    ForEach(Array(WorkspaceLogic.monthCells(month, calendar: calendar).enumerated()), id: \.offset) { _, day in
                        if let day { dayCell(day, entries: dayGroups[calendar.startOfDay(for: day)] ?? []) } else { Color.clear.frame(height: 48) }
                    }
                }.padding(.vertical, 4)
                Picker("Status", selection: $status) { ForEach(TaskStatusFilter.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Picker("Priorytet", selection: $priority) { Text("Wszystkie").tag(nil as TaskPriority?); ForEach(TaskPriority.allCases) { Text($0.label).tag(Optional($0)) } }
                Text("Kolor oznacza najwyższy priorytet danego dnia; liczba — zadania zgodne z filtrami.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                if selectedTasks.isEmpty { Text("Brak zadań na ten dzień.").foregroundStyle(.secondary) }
                ForEach(selectedTasks) { task in taskRow(task) }
                ForEach((s.data.plannedMeetings ?? []).filter { calendar.isDate($0.date, inSameDayAs: selected) }) { m in NavigationLink { NotesView(meetingID: m.id) } label: { Label(m.title, systemImage: "person.2") } }
                Button { editor = TaskEditorItem(task: nil) } label: { Label("Dodaj zadanie na ten dzień", systemImage: "plus.circle") }
            } header: { Text(selected.formatted(date: .complete, time: .omitted)) }
            Section("Bez terminu (\(tasks.filter { $0.due == nil }.count))") {
                ForEach(tasks.filter { $0.due == nil }) { task in taskRow(task) }
            }
        }.navigationTitle("Kalendarz zadań").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Szukaj zadań w kalendarzu")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } }; ToolbarItem(placement: .primaryAction) { Button("Dzisiaj") { selected = Date(); month = selected } } }
        .sheet(item: $editor) { item in TaskEditorView(task: item.task, suggestedDay: selected).environmentObject(s) }
    }
    private func dayCell(_ day: Date, entries: [Todo]) -> some View {
        let chosen = calendar.isDate(day, inSameDayAs: selected)
        let strongest = entries.max { $0.urgency().rank < $1.urgency().rank }?.urgency()
        return Button { selected = day } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))").font(.subheadline.weight(calendar.isDateInToday(day) ? .bold : .regular)).foregroundStyle(chosen ? Color.black : Color.primary)
                Text(entries.isEmpty ? " " : "\(entries.count)").font(.caption2.bold()).foregroundStyle(chosen ? Color.black : (strongest?.color ?? .secondary))
            if (s.data.plannedMeetings ?? []).contains(where: { calendar.isDate($0.date, inSameDayAs: day) }) { Image(systemName: "person.2.fill").font(.caption2).foregroundStyle(chosen ? Color.black : Color.mint) }
            }.frame(maxWidth: .infinity, minHeight: 48).background(chosen ? Color.mint : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), zadań: \(entries.count)").accessibilityAddTraits(chosen ? .isSelected : [])
    }
    private func taskRow(_ task: Todo) -> some View {
        HStack(spacing: 12) {
            Button { s.toggle(task) } label: { Image(systemName: task.done ? "checkmark.circle.fill" : "circle").foregroundStyle(task.done ? Color.mint : Color.secondary).font(.title2) }.buttonStyle(.borderless).accessibilityLabel(task.done ? "Otwórz ponownie" : "Zakończ zadanie")
            Button { editor = TaskEditorItem(task: task) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title).strikethrough(task.done).foregroundStyle(Color.primary)
                    HStack { Label(task.urgencyLabel(), systemImage: "flag.fill").foregroundStyle(task.urgency().color); Text(task.due.map { task.dateOnly == true ? "Cały dzień" : $0.formatted(date: .omitted, time: .shortened) } ?? "Bez terminu").foregroundStyle(.secondary) }.font(.caption)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.borderless)
        }
    }
}
