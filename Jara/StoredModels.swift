import Foundation

struct Conversation: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var file: String
    var text = ""
    var isCommand: Bool? = nil
    var transcriptProgress: TranscriptProgress? = nil
    var recordingGaps: Int? = nil
}
struct Todo: Codable, Identifiable {
    var id = UUID()
    var title: String
    var due: Date?
    var done = false
    var dateOnly: Bool? = nil
    var priority: TaskPriority? = nil
    var createdAt: Date? = nil
    var source: TaskSource? = nil
    var photoOrigin: PhotoTaskOrigin? = nil
    var leadHours: Double? = nil
    var basePriority: TaskPriority { priority ?? .normal }
    var effectivePriority: TaskPriority { basePriority }
    func deadline(calendar: Calendar = .current) -> Date? {
        guard let due else { return nil }
        return dateOnly == true ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: due)) : due
    }
    func urgency(now: Date = Date(), calendar: Calendar = .current) -> TaskPriority {
        guard !done, let end = deadline(calendar: calendar) else { return basePriority }
        let hours = end.timeIntervalSince(now) / 3600
        let slack = hours - max(0, leadHours ?? 0)
        let automatic: TaskPriority = slack <= 48 ? .urgent : slack <= 96 ? .high : slack <= 168 ? .normal : .low
        return automatic.rank > basePriority.rank ? automatic : basePriority
    }
    func urgencyRank(now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard !done, let end = deadline(calendar: calendar) else { return basePriority.rank }
        let hours = end.timeIntervalSince(now) / 3600
        if hours <= 0 { return 5 }
        if hours <= 24 || hours <= (leadHours ?? 0) { return 4 }
        return urgency(now: now, calendar: calendar).rank
    }
    func urgencyLabel(now: Date = Date()) -> String {
        guard !done, let end = deadline() else { return basePriority.label }
        let hours = end.timeIntervalSince(now) / 3600
        if hours <= 0 { return "Przeterminowany" }
        if hours <= 24 || hours <= (leadHours ?? 0) { return "Krytyczny" }
        return urgency(now: now).label
    }
}
struct Stored: Codable {
    var conversations: [Conversation] = []
    var tasks: [Todo] = []
    var meetings: [Meeting]? = nil
    var chatHistory: [JaraChatMessage]? = nil
    var personalNotes: [PersonalNote]? = nil
    var plannedMeetings: [PlannedMeeting]? = nil
}

struct PersonalNote: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var text = ""
    var created = Date()
    var updated = Date()
    var taskID: UUID? = nil
    var meetingID: UUID? = nil
    var pinned = false
    var archived = false
    var discussed = false
}
struct PlannedMeeting: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var date = Date()
}
