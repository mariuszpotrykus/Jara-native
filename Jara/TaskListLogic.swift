import Foundation

enum TaskPriority: String, Codable, CaseIterable, Identifiable {
    case low, normal, high, urgent
    var id: String { rawValue }
    var label: String { switch self { case .low: return "Niski"; case .normal: return "Normalny"; case .high: return "Wysoki"; case .urgent: return "Pilny" } }
    var rank: Int { Self.allCases.firstIndex(of: self) ?? 1 }
}
enum TaskSource: String, Codable, CaseIterable, Identifiable {
    case manual, voice, meeting, photo, text, unknown
    var id: String { rawValue }
    var label: String { switch self { case .manual: return "Ręcznie"; case .voice: return "Głosowo"; case .meeting: return "Spotkanie"; case .photo: return "Zdjęcie"; case .text: return "Tekst"; case .unknown: return "Nieznane" } }
}
enum TaskStatusFilter: String, CaseIterable, Identifiable {
    case all = "Wszystkie", open = "Otwarte", done = "Wykonane"
    var id: String { rawValue }
}
enum TaskDueFilter: String, CaseIterable, Identifiable {
    case all = "Dowolny", overdue = "Zaległe", today = "Dzisiaj", tomorrow = "Jutro", week = "Najbliższe 7 dni", future = "Przyszłe", none = "Bez terminu", dated = "Z terminem"
    var id: String { rawValue }
}
enum TaskSort: String, CaseIterable, Identifiable {
    case priority = "Priorytet: najwyższy", priorityLow = "Priorytet: najniższy", due = "Termin: najbliższy", dueLate = "Termin: najdalszy", newest = "Najnowsze", oldest = "Najstarsze", az = "Nazwa A–Z", za = "Nazwa Z–A"
    var id: String { rawValue }
}
struct TaskFilters: Equatable {
    var status: TaskStatusFilter = .all
    var due: TaskDueFilter = .all
    var priority: TaskPriority? = nil
    var source: TaskSource? = nil
    var count: Int { (status == .all ? 0 : 1) + (due == .all ? 0 : 1) + (priority == nil ? 0 : 1) + (source == nil ? 0 : 1) }
}
enum TaskListLogic {
    // Keep the selected calendar day independent of the time picker.
    static func combine(day: Date, time: Date, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0,
                             of: day, matchingPolicy: .nextTime, repeatedTimePolicy: .first) ?? day
    }
    static func remainingLabel(until end: Date, now: Date) -> String {
        let minutes = Int(max(0, end.timeIntervalSince(now)) / 60)
        if end <= now { return "Termin minął" }
        if minutes == 0 { return "Pozostało mniej niż 1 min" }
        let days = minutes / 1440, hours = (minutes % 1440) / 60, mins = minutes % 60
        if days > 0 { return "Pozostało: \(days) d. \(hours) godz." }
        if hours > 0 { return "Pozostało: \(hours) godz. \(mins) min" }
        return "Pozostało: \(mins) min"
    }

    static func overdue(_ task: Todo, now: Date, calendar: Calendar) -> Bool {
        guard !task.done, let due = task.due else { return false }
        return task.dateOnly == true ? calendar.startOfDay(for: due) < calendar.startOfDay(for: now) : due < now
    }
    static func source(_ task: Todo, meetings: [Meeting]) -> TaskSource {
        if let source = task.source { return source }
        return meetings.contains { $0.tasks.contains { $0.taskID == task.id } } ? .meeting : .unknown
    }
    static func dateMatches(_ t: Todo, _ filter: TaskDueFilter, now: Date, calendar: Calendar) -> Bool {
        if filter == .all { return true }
        if filter == .none { return t.due == nil }
        guard let due = t.due else { return false }
        let start = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: due)
        switch filter {
        case .all, .dated: return true
        case .none: return false
        case .overdue: return overdue(t, now: now, calendar: calendar)
        case .today: return day == start
        case .tomorrow: return day == calendar.date(byAdding: .day, value: 1, to: start)
        case .week: return day >= start && day < (calendar.date(byAdding: .day, value: 7, to: start) ?? start)
        case .future: return t.dateOnly == true ? day >= start : due >= now
        }
    }
    static func visible(_ tasks: [Todo], meetings: [Meeting] = [], query: String = "", filters: TaskFilters = TaskFilters(), sort: TaskSort = .priority, now: Date = Date(), calendar: Calendar = .current) -> [Todo] {
        var linked: [UUID: [String]] = [:]
        for meeting in meetings {
            for row in meeting.tasks { if let id = row.taskID { linked[id, default: []].append(contentsOf: [meeting.title, row.context, row.owner ?? ""]) } }
        }
        let words = TaskParser.fold(query).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let dateFormatter = DateFormatter(); dateFormatter.locale = Locale(identifier: "pl_PL"); dateFormatter.calendar = calendar; dateFormatter.timeZone = calendar.timeZone; dateFormatter.dateFormat = "dd.MM.yyyy yyyy-MM-dd HH:mm"
        let filtered = tasks.enumerated().filter { _, t in
            if filters.status == .open && t.done || filters.status == .done && !t.done { return false }
            if let p = filters.priority, p != t.urgency(now: now, calendar: calendar) { return false }
            let origin = t.source ?? (linked[t.id] == nil ? .unknown : .meeting)
            if let s = filters.source, s != origin { return false }
            if !dateMatches(t, filters.due, now: now, calendar: calendar) { return false }
            let fields = [t.owner ?? "", t.isWaiting ? "Oczekuję" : "", t.title, t.urgency(now: now, calendar: calendar).label, origin.label, t.done ? "Wykonane" : "Otwarte", t.due.map { dateFormatter.string(from: $0) } ?? "Bez terminu"] + (linked[t.id] ?? []) + (t.photoOrigin.map { [$0.text, $0.context, $0.evidence] } ?? [])
            let text = TaskParser.fold(fields.joined(separator: " "))
            return words.allSatisfy { text.contains($0) }
        }
        return filtered.sorted { a, b in
            let x = a.element, y = b.element
            switch sort {
            case .priority, .priorityLow:
                let xr = x.urgencyRank(now: now, calendar: calendar), yr = y.urgencyRank(now: now, calendar: calendar)
                if xr != yr { return sort == .priority ? xr > yr : xr < yr }
                let xs = x.deadline(calendar: calendar)?.addingTimeInterval(-3600 * (x.leadHours ?? 0)) ?? .distantFuture
                let ys = y.deadline(calendar: calendar)?.addingTimeInterval(-3600 * (y.leadHours ?? 0)) ?? .distantFuture
                if xs != ys { return xs < ys }
                if x.due != y.due { return (x.due ?? .distantFuture) < (y.due ?? .distantFuture) }
            case .due, .dueLate:
                if x.due != y.due {
                    guard let xd = x.due else { return false }; guard let yd = y.due else { return true }
                    return sort == .due ? xd < yd : xd > yd
                }
            case .newest, .oldest:
                let xd = x.createdAt ?? .distantPast, yd = y.createdAt ?? .distantPast
                if xd != yd { return sort == .newest ? xd > yd : xd < yd }
                return sort == .newest ? a.offset > b.offset : a.offset < b.offset
            case .az, .za:
                let cmp = x.title.compare(y.title, options: [.caseInsensitive], locale: Locale(identifier: "pl_PL"))
                if cmp != .orderedSame { return sort == .az ? cmp == .orderedAscending : cmp == .orderedDescending }
            }
            return a.offset < b.offset
        }.map(\.element)
    }
}
