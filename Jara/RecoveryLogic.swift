import Foundation

struct RecordingJournal: Codable {
    var id = UUID()
    var started: Date
    var voice: Bool
    var parts: [Conversation] = []
    var gaps = 0
    var pendingMerge: String? = nil
}

enum RecoveryLogic {
    static func decode(_ bytes: Data) throws -> Stored { try JSONDecoder().decode(Stored.self, from: bytes) }
    static func recovered(_ journal: RecordingJournal, existing: [Conversation], files: Set<String>) -> [Conversation] {
        let indexed = Set(existing.map(\.file))
        if let merged = journal.pendingMerge, indexed.contains(merged) { return [] }
        return journal.parts.enumerated().compactMap { index, part in
            guard files.contains(part.file), !indexed.contains(part.file) else { return nil }
            var copy = part
            copy.recoveredSession = journal.id
            copy.recoveredPart = index + 1
            copy.recordingGaps = journal.gaps
            return copy
        }
    }
    static func orphanFiles(_ files: Set<String>, existing: [Conversation], journal: RecordingJournal?, excluded: Set<String> = []) -> [String] {
        var known = Set(existing.map(\.file)).union(excluded)
        if let journal, let merged = journal.pendingMerge {
            if known.contains(merged) { known.formUnion(journal.parts.map(\.file)) }
            // An uncommitted export may contain useful audio; leave it visible for inspection.
        }
        return files.filter { $0.hasSuffix(".m4a") && !known.contains($0) }.sorted()
    }
    static let snapshotNames = ["state.previous.json", "state.older.json"]
}
