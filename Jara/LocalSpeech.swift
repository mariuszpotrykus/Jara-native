import Foundation
import AVFoundation
import Speech
#if canImport(WhisperKit)
import WhisperKit
#endif

@MainActor final class LocalSpeech {
    private(set) var lastWords: [TimedWord] = []
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var pending: CheckedContinuation<String, Error>?
    private var token: UUID?
    private var watchdog: Task<Void, Never>?
    #if canImport(WhisperKit)
    private var whisper: WhisperKit?
    #endif
    static var whisperAvailable: Bool {
        #if canImport(WhisperKit)
        true
        #else
        false
        #endif
    }
    static func failure(_ text: String) -> NSError { NSError(domain: "JARA.Speech", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
    func prepare(_ engine: SpeechEngine) async throws {
        if engine == .apple {
            let status = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
            guard status == .authorized else { throw Self.failure("Brak zgody na rozpoznawanie mowy.") }
            guard let r = SFSpeechRecognizer(locale: Locale(identifier: "pl-PL")), r.supportsOnDeviceRecognition, r.isAvailable else { throw Self.failure("Lokalne rozpoznawanie Apple jest niedostępne. Wybierz Whisper.") }
            recognizer = r
        } else {
            #if canImport(WhisperKit)
            if whisper == nil { whisper = try await WhisperKit(WhisperKitConfig(model: "tiny")) }
            #else
            throw Self.failure("Ta kompilacja nie zawiera Whispera. Wybierz Apple.")
            #endif
        }
    }
    func recognize(_ url: URL, engine: SpeechEngine) async throws -> String {
        lastWords = []
        if engine == .whisper {
            #if canImport(WhisperKit)
            guard let whisper else { throw Self.failure("Model Whisper nie został przygotowany.") }
            let results: [TranscriptionResult] = try await whisper.transcribe(audioPath: url.path, decodeOptions: DecodingOptions(task: .transcribe, language: "pl", skipSpecialTokens: true))
            return results.map(\.text).joined(separator: " ")
            #else
            throw Self.failure("Whisper niedostępny w tej kompilacji.")
            #endif
        }
        guard let recognizer else { throw Self.failure("Brak rozpoznawania Apple.") }
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<String, Error>) in
            let id = UUID(); token = id; pending = c
            let request = SFSpeechURLRecognitionRequest(url: url)
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = false
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self, self.token == id else { return }
                    if let result, result.isFinal {
                        self.lastWords = result.bestTranscription.segments.map { TimedWord(start: $0.timestamp, end: $0.timestamp + $0.duration, text: $0.substring) }
                        self.finish(.success(result.bestTranscription.formattedString), id: id)
                    }
                    else if let error {
                        let e = error as NSError
                        if e.domain == "kAFAssistantErrorDomain" && e.code == 1110 { self.finish(.success(""), id: id) }
                        else { self.finish(.failure(error), id: id) }
                    }
                }
            }
            watchdog = Task { @MainActor [weak self] in
                do { try await Task.sleep(nanoseconds: 90_000_000_000) } catch { return }
                self?.finish(.failure(Self.failure("Przekroczono czas rozpoznawania fragmentu.")), id: id)
            }
        }
    }
    private func finish(_ result: Result<String, Error>, id: UUID) {
        guard token == id, let c = pending else { return }
        token = nil; pending = nil; watchdog?.cancel(); watchdog = nil
        task?.cancel(); task = nil; c.resume(with: result)
    }
    func cancelApple() { if let token { finish(.failure(CancellationError()), id: token) } }
    func release() { cancelApple(); recognizer = nil
        #if canImport(WhisperKit)
        whisper = nil
        #endif
    }
    static func export(_ asset: AVURLAsset, start: Double, duration: Double, to url: URL) async throws {
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { throw failure("Nie można przygotować fragmentu audio.") }
        export.outputURL = url; export.outputFileType = .m4a
        export.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 60000), duration: CMTime(seconds: duration, preferredTimescale: 60000))
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in export.exportAsynchronously { c.resume() } }
        guard export.status == .completed else { throw export.error ?? failure("Nie udało się wyciąć fragmentu audio.") }
    }
}
