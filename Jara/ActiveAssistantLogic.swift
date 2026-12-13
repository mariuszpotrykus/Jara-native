import Foundation

enum TaskRepeat: String, Codable, CaseIterable, Identifiable {
    case daily, weekdays, weekly, monthly
    var id: String { rawValue }
    var label: String { switch self { case .daily: return "Codziennie"; case .weekdays: return "W dni robocze (pon.–pt.)"; case .weekly: return "Co tydzień"; case .monthly: return "Co miesiąc" } }
}
struct DailyBriefSettings: Codable, Equatable {
    var morning = false
    var morningHour = 8
    var morningMinute = 0
    var afternoon = false
    var afternoonHour = 15
    var afternoonMinute = 30
    var weekdaysOnly = true
    var workEndHour = 16
    var valid: Bool { (0...23).contains(morningHour) && (0...59).contains(morningMinute) && (0...23).contains(afternoonHour) && (0...59).contains(afternoonMinute) && (9...23).contains(workEndHour) }
}
struct BriefSlot: Equatable { let id: String; let hour: Int; let minute: Int; let weekday: Int?; let morning: Bool }
struct DayPlanItem: Identifiable { let task: Todo; let start: Date; let end: Date; let estimated: Bool; var id: UUID { task.id } }
struct DayPlan { var items: [DayPlanItem] = []; var unscheduled: [Todo] = []; var meetings: [PlannedMeeting] = [] }
struct DeadlineConflict: Identifiable { let date: Date; let titles: [String]; var id: Date { date } }
enum ActiveAssistantLogic {
    static func next(_ task: Todo, now: Date, calendar: Calendar = .current) -> Todo? {
        guard task.done, task.nextOccurrenceID == nil, let rule = task.repeatRule, let due = task.due else { return nil }
        let anchor = task.repeatAnchorDay ?? calendar.component(.day, from: due)
        guard (1...31).contains(anchor) else { return nil }
        // Jump near today rather than iterating years of missed occurrences.
        let today = calendar.startOfDay(for: now), original = calendar.startOfDay(for: due)
        let delta = max(0, calendar.dateComponents([.day], from: original, to: today).day ?? 0)
        var cursor = due
        switch rule {
        case .daily, .weekdays: cursor = calendar.date(byAdding: .day, value: max(0, delta - 1), to: due) ?? due
        case .weekly: cursor = calendar.date(byAdding: .day, value: max(0, delta / 7 - 1) * 7, to: due) ?? due
        case .monthly:
            let a = calendar.dateInterval(of: .month, for: due)?.start ?? due
            let b = calendar.dateInterval(of: .month, for: now)?.start ?? now
            let months = max(0, (calendar.dateComponents([.month], from: a, to: b).month ?? 0) - 1)
            cursor = calendar.date(byAdding: .month, value: months, to: due) ?? due
        }
        for _ in 0..<45 {
            let candidate: Date?
            if rule == .monthly {
                guard let month = calendar.date(byAdding: .month, value: 1, to: cursor), let range = calendar.range(of: .day, in: .month, for: month) else { return nil }
                var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: month)
                components.day = min(anchor, range.count)
                // Preserve intended time from original due, even after a DST transition.
                let time = calendar.dateComponents([.hour,.minute,.second], from: due)
                components.hour = time.hour; components.minute = time.minute; components.second = time.second
                candidate = calendar.date(from: components)
            } else { candidate = calendar.date(byAdding: .day, value: rule == .weekly ? 7 : 1, to: cursor) }
            guard let date = candidate, date > cursor else { return nil }; cursor = date
            if rule == .weekdays && [1,7].contains(calendar.component(.weekday, from: date)) { continue }
            let end = task.dateOnly == true ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date : date
            guard end > now else { continue }
            return Todo(title: task.title, due: date, dateOnly: task.dateOnly, priority: task.priority, createdAt: now, source: .manual, leadHours: task.leadHours, owner: task.owner, projectID: task.projectID, repeatRule: rule, repeatAnchorDay: anchor, checklist: ProjectManagementLogic.recurringChecklist(task))
        }
        return nil
    }
    static func slots(_ settings: DailyBriefSettings) -> [BriefSlot] {
        guard settings.valid else { return [] }
        let days: [Int?] = settings.weekdaysOnly ? [2,3,4,5,6] : [nil]
        return days.flatMap { day in
            var result: [BriefSlot] = []
            if settings.morning { result.append(.init(id: "jara-brief-am-\(day ?? 0)", hour: settings.morningHour, minute: settings.morningMinute, weekday: day, morning: true)) }
            if settings.afternoon { result.append(.init(id: "jara-brief-pm-\(day ?? 0)", hour: settings.afternoonHour, minute: settings.afternoonMinute, weekday: day, morning: false)) }
            return result
        }
    }
    static var slotIDs: [String] { ["am","pm"].flatMap { prefix in [0,2,3,4,5,6].map { "jara-brief-\(prefix)-\($0)" } } }
    static func risks(_ tasks: [Todo], now: Date, calendar: Calendar = .current) -> [Todo] {
        CommandCenterLogic.sortedOpen(tasks, now: now, calendar: calendar).filter { $0.urgencyRank(now: now, calendar: calendar) >= 3 || CommandCenterLogic.needsFollowUp($0, now: now) }
    }
    static func conflicts(_ data: Stored, now: Date) -> [DeadlineConflict] {
        var groups: [Date: [String]] = [:]
        for t in data.tasks where !t.done && t.dateOnly != true { if let due = t.due, due >= now { groups[due, default: []].append(t.title) } }
        for m in data.plannedMeetings ?? [] where m.date >= now { groups[m.date, default: []].append("Spotkanie: " + m.title) }
        return groups.filter { $0.value.count > 1 }.map { DeadlineConflict(date: $0.key, titles: $0.value.sorted()) }.sorted { $0.date < $1.date }
    }
    static func plan(_ data: Stored, now: Date, calendar: Calendar = .current) -> DayPlan {
        let hour = (data.dailyBrief?.valid == true ? data.dailyBrief?.workEndHour : nil) ?? 16
        let end = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
        let start = max(now, calendar.date(bySettingHour: 8, minute: 0, second: 0, of: now) ?? now)
        let meetings = (data.plannedMeetings ?? []).filter { calendar.isDate($0.date, inSameDayAs: now) && $0.date.addingTimeInterval(1800) > start }.sorted { $0.date < $1.date }
        var result = DayPlan(meetings: meetings)
        var cursor = start
        for t in CommandCenterLogic.sortedOpen(data.tasks, now: now, calendar: calendar) where !t.isWaiting {
            if !ProjectManagementLogic.blockers(t, in: data.tasks).isEmpty { result.unscheduled.append(t); continue }
            let hours = t.leadHours ?? 0
            let known = hours.isFinite && hours > 0
            let duration = known ? hours * 3600 : 1800
            var slot = cursor
            for m in meetings where m.date.addingTimeInterval(1800) > slot && m.date < slot.addingTimeInterval(duration) { slot = max(slot, m.date.addingTimeInterval(1800)) }
            let finish = slot.addingTimeInterval(duration)
            let deadline = t.deadline(calendar: calendar) ?? .distantFuture
            // Overdue work may still be planned today; flag it separately as a risk.
            if finish <= end && (deadline <= now || finish <= deadline) { result.items.append(.init(task: t, start: slot, end: finish, estimated: !known)); cursor = finish }
            else { result.unscheduled.append(t) }
        }
        return result
    }
}
