import Foundation

// Speaker names are supplied/confirmed by the user. No identity is inferred from audio.
struct SpeechSlice: Codable, Equatable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var text: String
    var speaker: String? = nil
    var suggestedGroup: Int? = nil
}
struct TimedWord: Codable, Equatable {
    var start: Double
    var end: Double
    var text: String
}
enum AgendaStatus: String, Codable, CaseIterable, Identifiable {
    case discussed, partial, unresolved, unknown
    var id: String { rawValue }
    var label: String {
        switch self { case .discussed: return "Omówiono"; case .partial: return "Częściowo"; case .unresolved: return "Nie omówiono"; case .unknown: return "Nieustalone" }
    }
}
struct AgendaProposal: Codable, Equatable {
    var note_id: UUID
    var status: AgendaStatus
    var evidence: String
    var outcome: String
}
struct AgendaReview: Codable, Equatable, Identifiable {
    var id: UUID
    var topic: String
    var status: AgendaStatus
    var evidence: String
    var outcome: String
    var confirmed = false
}
enum IntelligentMeetingLogic {
    static func timedSlices(_ words: [TimedWord], offset: Double, duration: Double) -> [SpeechSlice] {
        var slices: [SpeechSlice] = []
        for w in words.sorted(by: { $0.start < $1.start }) {
            guard w.start.isFinite, w.end.isFinite, !w.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let start = max(0, min(duration, w.start)) + offset
            let end = max(0, min(duration, w.end)) + offset
            guard end > start else { continue }
            if let last = slices.last, start - last.end < 0.65, end - last.start <= 5.5 {
                slices[slices.count - 1].end = max(last.end, end)
                slices[slices.count - 1].text += " " + w.text
            } else { slices.append(SpeechSlice(start: start, end: end, text: w.text)) }
        }
        return slices
    }
    static func slices(_ c: Conversation) -> [SpeechSlice] {
        if let saved = c.speakerSlices { return saved }
        guard let p = c.transcriptProgress else { return [] }
        var result: [SpeechSlice] = []
        for (i, text) in p.parts.enumerated() where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let (start, length) = p.interval(at: i)
            let timed = (p.timedSlices ?? []).filter { $0.start >= start && $0.start < start + length }
            if !timed.isEmpty { result += timed }
            else if length > 0 { result.append(SpeechSlice(start: start, end: start + length, text: text)) }
        }
        return result
    }
    static func split(_ slice: SpeechSlice, at: Double, first: String, second: String) -> [SpeechSlice]? {
        let a = first.trimmingCharacters(in: .whitespacesAndNewlines), b = second.trimmingCharacters(in: .whitespacesAndNewlines)
        guard at.isFinite, at > slice.start + 0.15, at < slice.end - 0.15, !a.isEmpty, !b.isEmpty else { return nil }
        return [SpeechSlice(start: slice.start, end: at, text: a), SpeechSlice(start: at, end: slice.end, text: b)]
    }
    static func names(_ c: Conversation) -> [String] {
        var seen = Set<String>()
        return (["Mariusz"] + (c.participantNames ?? []) + slices(c).compactMap(\.speaker)).compactMap { name in
            guard let name = CommandCenterLogic.cleanOwner(name), seen.insert(TaskParser.fold(name)).inserted else { return nil }; return name
        }
    }
    static func agenda(_ notes: [PersonalNote], plannedID: UUID?) -> [PersonalNote] {
        guard let plannedID else { return [] }
        return notes.filter { $0.meetingID == plannedID && !$0.archived }.sorted { $0.created < $1.created }
    }
    static func review(_ proposals: [AgendaProposal], notes: [PersonalNote], transcript: String) -> [AgendaReview] {
        notes.map { n in
            let p = proposals.first { $0.note_id == n.id }
            let verified = p.map { MeetingAnalysis.evidenceMatches($0.evidence, transcript: transcript) } ?? false
            // Missing evidence never proves that an agenda item was not discussed.
            let status = verified ? (p?.status ?? .unknown) : .unknown
            let topic = [n.title,n.text].filter { !$0.isEmpty }.joined(separator: " — ")
            return AgendaReview(id: n.id, topic: topic, status: status, evidence: p?.evidence ?? "", outcome: p?.outcome ?? "")
        }
    }
    static func stamp(_ seconds: Double) -> String {
        let s = Int(max(0, min(359999, seconds.isFinite ? seconds : 0)))
        return String(format: "%02d:%02d:%02d", s/3600, (s/60)%60, s%60)
    }
}

// Experimental acoustic similarity, not a trained diarization model. No stored voiceprints.
enum AcousticGrouping {
    // Compare coarse spectral energy distribution on normalized voiced-like frames.
    // Input is mono 8 kHz, already downsampled. Skip quiet frames.
    static func descriptor(_ signal: [Float]) -> [Double]? {
        guard signal.count >= 6400, signal.count <= 64000 else { return nil }
        let n = 256
        let frequencies: [Double] = [125, 250, 375, 500, 750, 1000, 1500, 2250, 3000]
        let coeff = frequencies.map { 2 * cos(2 * Double.pi * $0 / 8000) }
        let window = (0..<n).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(n-1)) }
        var accum = Array(repeating: 0.0, count: coeff.count)
        var frames = 0
        for i in stride(from: 0, through: signal.count - n, by: 256) {
            let energy = (0..<n).reduce(0.0) { $0 + Double(signal[i+$1]) * Double(signal[i+$1]) } / Double(n)
            guard energy > 0.000025 else { continue }
            let frame = (0..<n).map { Double(signal[i+$0]) * window[$0] }
            var bands: [Double] = []
            for k in coeff {
                var a = 0.0, b = 0.0
                for sample in frame { let z = sample + k*a - b; b = a; a = z }
                bands.append(log(max(1e-10, a*a + b*b - k*a*b)))
            }
            let mean = bands.reduce(0,+) / Double(bands.count)
            for j in bands.indices { accum[j] += bands[j] - mean }
            frames += 1
        }
        guard frames >= 8 else { return nil }
        let avg = accum.map { $0 / Double(frames) }
        let norm = sqrt(avg.reduce(0) { $0 + $1*$1 })
        guard norm.isFinite, norm > 0.01 else { return nil }
        return avg.map { $0 / norm }
    }
    static func groups(_ features: [[Double]?], threshold: Double = 0.95) -> [Int?] {
        // Complete-link similarity avoids chaining dissimilar samples. Singletons stay unknown.
        var clusters: [[Int]] = []
        for (i, feature) in features.enumerated() {
            guard let f = feature, !f.isEmpty, f.allSatisfy(\.isFinite) else { continue }
            var best: Int?; var score = threshold
            for (j, members) in clusters.enumerated() {
                let similarity = members.compactMap { features[$0] }.map { g -> Double in
                    guard g.count == f.count else { return -1 }; return zip(g,f).reduce(0) { $0 + $1.0*$1.1 }
                }.min() ?? -1
                if similarity >= score { score = similarity; best = j }
            }
            if let best { clusters[best].append(i) } else { clusters.append([i]) }
        }
        var result = Array<Int?>(repeating: nil, count: features.count)
        var group = 0
        for cluster in clusters where cluster.count >= 2 { group += 1; for i in cluster { result[i] = group } }
        return result
    }
}
