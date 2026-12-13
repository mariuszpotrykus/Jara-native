import Foundation
import AVFoundation

enum LocalSpeakerGrouping {
    static func suggest(url: URL, slices: [SpeechSlice]) throws -> [SpeechSlice] {
        // Do not process very long or coarse multi-speaker slices. They can be split manually.
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let rate = format.sampleRate
        guard rate.isFinite, rate >= 8000, rate <= 192000, format.channelCount > 0, !format.isInterleaved else { throw MeetingAnalysis.error("Nieobsługiwany format próbek audio.") }
        var features: [[Double]?] = []
        for slice in slices {
            let duration = slice.end - slice.start
            guard slice.start.isFinite, duration.isFinite, slice.start >= 0, duration >= 0.8, duration <= 8, slice.start < Double(file.length)/rate else { features.append(nil); continue }
            let start = AVAudioFramePosition(slice.start * rate)
            let count = AVAudioFrameCount(min(Double(file.length - start), duration * rate))
            guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { features.append(nil); continue }
            file.framePosition = start
            try file.read(into: buffer, frameCount: count)
            guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { features.append(nil); continue }
            let samples = Int(buffer.frameLength)
            let outCount = Int(Double(samples) * 8000 / rate)
            let ratio = rate / 8000
            var mono: [Float] = []; mono.reserveCapacity(outCount)
            for i in 0..<outCount {
                let a = Int(Double(i) * ratio), b = min(samples, max(a+1, Int(Double(i+1) * ratio)))
                var sum: Float = 0
                for k in a..<b { sum += channels[0][k] }
                mono.append(sum / Float(b-a))
            }
            features.append(AcousticGrouping.descriptor(mono))
        }
        let labels = AcousticGrouping.groups(features)
        return zip(slices, labels).map { slice, group in var result = slice; result.suggestedGroup = group; return result }
    }
}
