import Foundation

struct WorkProject: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var details = ""
    var archived = false
}
struct TaskReminder: Equatable {
    let id: String
    let date: Date
    let title: String
    let body: String
}
enum CommandCenterLogic {
    static func cleanOwner(_ owner: String?) -> String? {
        let text = (owner ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
    static func sortedOpen(_ tasks: [Todo], now: Date, calendar: Calendar = .current) -> [Todo] {
        TaskListLogic.visible(tasks, filters: TaskFilters(status: .open), now: now, calendar: calendar)
    }
    static func focus(_ tasks: [Todo], now: Date, calendar: Calendar = .current) -> [Todo] {
        sortedOpen(tasks, now: now, calendar: calendar).filter { !$0.isWaiting && ProjectManagementLogic.blockers($0, in: tasks).isEmpty && ($0.urgencyRank(now: now, calendar: calendar) >= 3 || ($0.due.map { calendar.isDate($0, inSameDayAs: now) } ?? false)) }
    }
    static func waiting(_ tasks: [Todo]) -> [Todo] {
        tasks.filter(\.isWaiting).sorted {
            let a = $0.followUp ?? .distantFuture, b = $1.followUp ?? .distantFuture
            if a != b { return a < b }
            return ($0.waitingSince ?? .distantFuture) < ($1.waitingSince ?? .distantFuture)
        }
    }
    static func needsFollowUp(_ t: Todo, now: Date) -> Bool {
        t.isWaiting && (t.followUp.map { $0 <= now } ?? false)
    }
    static func upcoming(_ meetings: [PlannedMeeting], now: Date) -> [PlannedMeeting] {
        meetings.filter { $0.date >= now }.sorted { $0.date < $1.date }
    }
    static func reminders(_ task: Todo, now: Date) -> [TaskReminder] {
        guard !task.done else { return [] }
        var result: [TaskReminder] = []
        if task.dateOnly != true, let due = task.due, due > now {
            result.append(TaskReminder(id: task.id.uuidString, date: due, title: "JARA – termin zadania", body: task.title))
        }
        if !task.isWaiting, let end = task.deadline(), let lead = task.leadHours, lead.isFinite, lead > 0 {
            let start = end.addingTimeInterval(-lead * 3600)
            if start > now { result.append(TaskReminder(id: task.id.uuidString + "-lead", date: start, title: "JARA – rozpocznij zadanie", body: task.title)) }
        }
        if task.isWaiting, let date = task.followUp, date > now {
            result.append(TaskReminder(id: task.id.uuidString + "-followup", date: date, title: "JARA – sprawdź odpowiedź", body: task.title + (cleanOwner(task.owner).map { " · " + $0 } ?? "")))
        }
        return result
    }
    static func reminderIDs(_ id: UUID) -> [String] { [id.uuidString, id.uuidString + "-followup", id.uuidString + "-lead"] }
    static func progress(_ tasks: [Todo], projectID: UUID) -> (done: Int, total: Int) {
        let linked = tasks.filter { $0.projectID == projectID }
        return (linked.filter(\.done).count, linked.count)
    }
    static func projectName(_ id: UUID?, in projects: [WorkProject]) -> String? {
        projects.first { $0.id == id }?.title
    }
}
