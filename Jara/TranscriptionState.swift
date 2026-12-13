import Foundation

enum SpeechEngine: String, Codable, CaseIterable, Identifiable {
    case apple, whisper
    var id: String { rawValue }
    var label: String { self == .apple ? "Apple (lokalnie)" : "Whisper Tiny (lokalnie)" }
}

struct TranscriptProgress: Codable, Equatable {
    static let seconds: Double = 25
    var total: Int
    var duration: Double
    var parts: [String] = []
    var engines: [SpeechEngine] = []
    var skipped: [Int]? = nil
    var timedSlices: [SpeechSlice]? = nil
    var next: Int { parts.count }
    var finished: Bool { next == total }
    var text: String { parts.filter { !$0.isEmpty }.joined(separator: "\n") }
    init(duration: Double) {
        self.duration = duration
        self.total = max(1, Int(ceil(duration / Self.seconds)))
    }
    func interval(at index: Int) -> (Double, Double) {
        let start = Double(index) * Self.seconds
        return (start, max(0, min(Self.seconds, duration - start)))
    }
    mutating func append(_ text: String, engine: SpeechEngine, skipped: Bool = false) {
        guard !finished else { return }
        if skipped { self.skipped = (self.skipped ?? []) + [next] }
        parts.append(text); engines.append(engine)
    }
}
