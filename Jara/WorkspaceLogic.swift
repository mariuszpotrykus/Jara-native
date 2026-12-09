import Foundation

struct JaraChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, assistant }
    var id = UUID()
    var role: Role
    var text: String
    var date = Date()
}

enum WorkspaceLogic {
    static func monthStart(_ date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }
    // Monday-first grid, including blank cells for days outside the month.
    static func monthCells(_ date: Date, calendar: Calendar) -> [Date?] {
        let first = monthStart(date, calendar: calendar)
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 0
        var cells = Array<Date?>(repeating: nil, count: offset)
        cells += (0..<count).map { calendar.date(byAdding: .day, value: $0, to: first) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }
    static func byDay(_ tasks: [Todo], calendar: Calendar) -> [Date: [Todo]] {
        Dictionary(grouping: tasks.filter { $0.due != nil }, by: { calendar.startOfDay(for: $0.due!) })
    }
    static func deleting(_ tasks: [Todo], ids: Set<UUID>, completedOnly: Bool) -> (kept: [Todo], removed: [Todo]) {
        let removed = tasks.filter { ids.contains($0.id) && (!completedOnly || $0.done) }
        let removedIDs = Set(removed.map(\.id))
        return (tasks.filter { !removedIDs.contains($0.id) }, removed)
    }
    static func chatPrompt(context: String, history: [JaraChatMessage], question: String) -> String {
        // Bounded context; don't split or include current question twice.
        let recent = Array(history.suffix(12)).map { ["role": $0.role.rawValue, "text": String($0.text.prefix(6000))] }
        let encoded = (try? JSONSerialization.data(withJSONObject: recent, options: [.sortedKeys])) ?? Data("[]".utf8)
        return context + "\nHistoria rozmowy (JSON, wcześniejsze wiadomości):\n" + (String(data: encoded, encoding: .utf8) ?? "[]") + "\nAktualne pytanie użytkownika:\n" + question
    }
}
