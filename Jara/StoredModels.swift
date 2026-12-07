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
}
struct Stored: Codable {
    var conversations: [Conversation] = []
    var tasks: [Todo] = []
}
