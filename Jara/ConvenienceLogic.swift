import Foundation

enum QuickRoute: String, CaseIterable, Identifiable {
    case today, tasks, note, voice, meeting, calendar
    var id: String { rawValue }
    static let scheme = "jara-personal"
    static func parse(_ url: URL) -> QuickRoute? {
        guard url.scheme == scheme, url.path.isEmpty, url.query == nil, url.fragment == nil,
              url.user == nil, url.password == nil, url.port == nil, let host = url.host else { return nil }
        return QuickRoute(rawValue: host)
    }
}
struct CalendarDraft: Identifiable {
    let id = UUID()
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    static func task(_ task: Todo, calendar: Calendar = .current) -> CalendarDraft? {
        guard let due = task.due else { return nil }
        if task.dateOnly == true {
            let start = calendar.startOfDay(for: due)
            guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            return CalendarDraft(title: task.title, start: start, end: end, allDay: true)
        }
        return CalendarDraft(title: task.title, start: due, end: due.addingTimeInterval(15 * 60), allDay: false)
    }
    static func meeting(_ meeting: PlannedMeeting) -> CalendarDraft {
        CalendarDraft(title: meeting.title, start: meeting.date, end: meeting.date.addingTimeInterval(30 * 60), allDay: false)
    }
}
