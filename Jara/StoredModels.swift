import Foundation

struct Conversation: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var file: String
    var text = ""
    var isCommand: Bool? = nil
    var transcriptProgress: TranscriptProgress? = nil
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
    var effectivePriority: TaskPriority { priority ?? .normal }
}
struct Stored: Codable {
    var conversations: [Conversation] = []
    var tasks: [Todo] = []
    var meetings: [Meeting]? = nil
}
