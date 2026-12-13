import Foundation

struct TaskChecklistItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false
}
struct TaskWorkSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date? = nil
    func seconds(at now: Date) -> Double { max(0, (end ?? now).timeIntervalSince(start)) }
}
enum ProjectLane: String, CaseIterable, Identifiable {
    case ready, doing, waiting, blocked, done
    var id: String { rawValue }
    var label: String {
        switch self { case .ready: return "Do zrobienia"; case .doing: return "W toku"; case .waiting: return "Oczekuję"; case .blocked: return "Zablokowane"; case .done: return "Wykonane" }
    }
}
struct ProjectTimelineItem: Identifiable {
    let task: Todo
    let start: Date
    let end: Date
    let estimated: Bool
    var id: UUID { task.id }
}
enum ProjectManagementLogic {
    static func blockers(_ task: Todo, in tasks: [Todo]) -> [UUID] {
        let completed = Set(tasks.filter(\.done).map(\.id))
        return (task.prerequisiteIDs ?? []).filter { !completed.contains($0) }
    }
    static func canAdd(_ prerequisite: UUID, to task: UUID, in tasks: [Todo]) -> Bool {
        guard prerequisite != task, tasks.contains(where: { $0.id == prerequisite }), tasks.contains(where: { $0.id == task }) else { return false }
        var links: [UUID: [UUID]] = [:]
        for t in tasks { links[t.id] = t.prerequisiteIDs ?? [] }
        var visited = Set<UUID>(), pending = [prerequisite]
        while let id = pending.popLast() {
            if id == task { return false }
            if visited.insert(id).inserted { pending.append(contentsOf: links[id] ?? []) }
        }
        return true
    }
    static func lane(_ task: Todo, in tasks: [Todo]) -> ProjectLane {
        if task.done { return .done }
        if !blockers(task, in: tasks).isEmpty { return .blocked }
        if task.isWaiting { return .waiting }
        return task.projectStartedAt == nil ? .ready : .doing
    }
    static func stopTimer(_ task: inout Todo, now: Date) {
        guard var sessions = task.workSessions else { return }
        for i in sessions.indices where sessions[i].end == nil { sessions[i].end = max(now, sessions[i].start) }
        task.workSessions = sessions
    }
    static func move(_ task: Todo, to lane: ProjectLane, in tasks: [Todo], now: Date) -> Todo? {
        guard lane != .blocked else { return nil }
        if lane == .done || lane == .doing { guard blockers(task, in: tasks).isEmpty else { return nil } }
        var t = task
        t.done = lane == .done
        if lane == .waiting { t.waitingSince = t.waitingSince ?? now } else { t.waitingSince = nil; t.followUp = nil }
        if lane == .doing { t.projectStartedAt = t.projectStartedAt ?? now }
        if lane == .ready { t.projectStartedAt = nil }
        if lane != .doing { stopTimer(&t, now: now) }
        return t
    }
    static func startTimer(_ task: Todo, in tasks: [Todo], now: Date) -> Todo? {
        guard !task.done, !task.isWaiting, blockers(task, in: tasks).isEmpty,
              !tasks.contains(where: { ($0.workSessions ?? []).contains { $0.end == nil } }) else { return nil }
        var t = task
        t.projectStartedAt = t.projectStartedAt ?? now
        t.workSessions = (t.workSessions ?? []) + [TaskWorkSession(start: now)]
        return t
    }
    static func worked(_ task: Todo, now: Date) -> Double { (task.workSessions ?? []).reduce(0) { $0 + $1.seconds(at: now) } }
    static func duration(_ seconds: Double) -> String {
        let minutes = Int(min(max(0, seconds / 60), Double(Int32.max)))
        return "\(minutes / 60) godz. \(minutes % 60) min"
    }
    static func nextActions(_ tasks: [Todo], all: [Todo], now: Date) -> [Todo] {
        CommandCenterLogic.sortedOpen(tasks, now: now).filter { !$0.isWaiting && blockers($0, in: all).isEmpty }
    }
    static func timeline(_ tasks: [Todo], calendar: Calendar = .current) -> [ProjectTimelineItem] {
        tasks.compactMap { t -> ProjectTimelineItem? in
            guard let end = t.deadline(calendar: calendar) else { return nil }
            let known = t.leadHours.map { $0.isFinite && $0 > 0 } ?? false
            let start = t.plannedStart ?? end.addingTimeInterval(-(known ? min(t.leadHours ?? 0, 720) * 3600 : 1800))
            return ProjectTimelineItem(task: t, start: min(start, end), end: end, estimated: t.plannedStart == nil && !known)
        }.sorted { $0.start < $1.start }
    }
    static func recurringChecklist(_ task: Todo) -> [TaskChecklistItem]? {
        task.checklist?.map { TaskChecklistItem(title: $0.title) }
    }
}
