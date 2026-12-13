import SwiftUI
import AVFoundation
import Speech
import UserNotifications
import UIKit

@MainActor final class JaraStore: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var data = Stored()
    @Published private(set) var restoreGeneration = UUID()
    @Published var recording = false
    @Published var playing: UUID?
    @Published var started: Date?
    @Published var message = ""
    @Published var busy = false
    @Published var voiceMode = false
    @Published var drafts: [TaskDraft] = []
    @Published var review = false
    @Published var assistantReview = false
    @Published var assistantInput = ""
    @Published var tab = 0
    @Published var todayOnly = false
    @Published var taskFilterReset = 0
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var sampleStop: Task<Void, Never>?
    @Published var engine: SpeechEngine = .apple { didSet { UserDefaults.standard.set(engine.rawValue, forKey: "JaraSpeechEngine") } }
    @Published var spokenReplies = true { didSet { UserDefaults.standard.set(spokenReplies, forKey: "JaraSpokenReplies") } }
    @Published var processingID: UUID?
    @Published var processingStatus = ""
    @Published var pauseRequested = false
    private let localSpeech = LocalSpeech()
    private let speaker = AVSpeechSynthesizer()
    private var interruption: NSObjectProtocol?
    private var recoveryObservers: [NSObjectProtocol] = []
    private var retryTask: Task<Void, Never>?
    private var segments: [Conversation] = []
    private var interrupted = false
    private var journal: RecordingJournal?
    @Published private(set) var storageBlocked = false
    @Published private(set) var backupInProgress = false
    @Published private(set) var recoveryStatus = ""
    private var journalURL: URL { folder.appendingPathComponent("recording-journal.json") }
    private func writeProtected(_ bytes: Data, to url: URL) throws {
        try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func writeJournal(_ value: RecordingJournal) throws {
        try writeProtected(JSONEncoder().encode(value), to: journalURL)
        journal = value
    }
    private func clearJournal() {
        if FileManager.default.fileExists(atPath: journalURL.path) {
            do { try FileManager.default.removeItem(at: journalURL) }
            catch { recoveryStatus = "Nie usunięto dziennika. Zostanie sprawdzony przy kolejnym uruchomieniu."; return }
        }
        journal = nil
    }
    @Published var microphoneLive = false
    @Published var recordingGaps = 0
    @Published var recordingStatus = ""
    @Published var priorityClock = Date()
    private var clockTask: Task<Void, Never>?
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Jara", isDirectory: true)
    private var stateURL: URL { folder.appendingPathComponent("state.json") }
    override init() {
        super.init()
        if let value = UserDefaults.standard.string(forKey: "JaraSpeechEngine"), let e = SpeechEngine(rawValue: value), e == .apple || LocalSpeech.whisperAvailable { engine = e }
        if UserDefaults.standard.object(forKey: "JaraSpokenReplies") != nil { spokenReplies = UserDefaults.standard.bool(forKey: "JaraSpokenReplies") }
        do {
            try BackupRestore.recoverInterruptedSwap(folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let fm = FileManager.default
            if fm.fileExists(atPath: stateURL.path) {
                do { data = try RecoveryLogic.decode(Data(contentsOf: stateURL)) }
                catch {
                    var restored = false
                    for name in RecoveryLogic.snapshotNames {
                        let url = folder.appendingPathComponent(name)
                        if let bytes = try? Data(contentsOf: url), let valid = try? RecoveryLogic.decode(bytes) {
                            // Preserve damaged file before replacing it. Never overwrite it silently.
                            try fm.copyItem(at: stateURL, to: folder.appendingPathComponent("state-damaged-\(UUID().uuidString).json"))
                            try writeProtected(bytes, to: stateURL)
                            data = valid; restored = true
                            recoveryStatus = "Odzyskano ostatnią poprawną kopię danych. Najnowsze zmiany mogą być nieobecne."
                            break
                        }
                    }
                    if !restored { throw error }
                }
            } else {
                // A missing primary file may indicate interrupted migration, not a fresh installation.
                let available = RecoveryLogic.snapshotNames.filter { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }
                if !available.isEmpty {
                    var restored = false
                    for name in available {
                        if let bytes = try? Data(contentsOf: folder.appendingPathComponent(name)), let valid = try? RecoveryLogic.decode(bytes) {
                            try writeProtected(bytes, to: stateURL); data = valid; restored = true
                            recoveryStatus = "Odzyskano dane z lokalnej kopii."
                            break
                        }
                    }
                    if !restored { throw LocalSpeech.failure("Brak czytelnej kopii danych") }
                }
            }
            let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey])
            let audio = Set(files.filter { $0.pathExtension == "m4a" && ((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0 }.map(\.lastPathComponent))
            let savedJournal = try? JSONDecoder().decode(RecordingJournal.self, from: Data(contentsOf: journalURL))
            if let savedJournal {
                if let merged = savedJournal.pendingMerge, data.conversations.contains(where: { $0.file == merged }) {
                    data.mergedSourceFiles = Array(Set(data.mergedSourceFiles ?? []).union(savedJournal.parts.map(\.file))).sorted()
                }
                let recovered = RecoveryLogic.recovered(savedJournal, existing: data.conversations, files: audio)
                data.conversations.append(contentsOf: recovered)
                if !recovered.isEmpty { recoveryStatus += " Odzyskano \(recovered.count) fragment(y) przerwanego spotkania. Sprawdź ich odtwarzanie." }
            }
            for name in RecoveryLogic.orphanFiles(audio, existing: data.conversations, journal: savedJournal, excluded: Set(data.mergedSourceFiles ?? [])) {
                let file = folder.appendingPathComponent(name)
                data.conversations.append(Conversation(date: (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date(), file: name))
            }
            data.conversations.sort { $0.date > $1.date }
            try persist()
            if savedJournal != nil { clearJournal() }
            else if fm.fileExists(atPath: journalURL.path) {
                try fm.moveItem(at: journalURL, to: folder.appendingPathComponent("journal-damaged-\(UUID().uuidString).json"))
                recoveryStatus += " Dziennik nagrania był nieczytelny; zachowano jego kopię."
            }
        } catch { storageBlocked = true; message = "Nie udało się bezpiecznie odczytać danych. Zapis zablokowany, aby nie nadpisać plików: \(error.localizedDescription)" }
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in
                guard let self, self.recording else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue {
                    self.interrupted = true; self.suspendRecording()
                } else if type == AVAudioSession.InterruptionType.ended.rawValue {
                    self.interrupted = false; self.resumeRecording()
                }
            }
        }
        for name in [AVAudioSession.mediaServicesWereResetNotification, AVAudioSession.routeChangeNotification, UIApplication.didBecomeActiveNotification] {
            recoveryObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if name == AVAudioSession.mediaServicesWereResetNotification { self.interrupted = false; self.suspendRecording() }
                    if name == UIApplication.didBecomeActiveNotification { self.interrupted = false; self.priorityClock = Date() }
                    if self.recording && self.recorder?.isRecording != true { self.suspendRecording(); self.resumeRecording() }
                }
            })
        }
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 30_000_000_000) } catch { return }
                self?.priorityClock = Date()
            }
        }
    }

    func persist() throws {
        guard !storageBlocked else { throw LocalSpeech.failure("Zapis zablokowany. Wyeksportuj kopię danych.") }
        guard !backupInProgress else { throw LocalSpeech.failure("Trwa eksport kopii danych.") }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(data)
        let fm = FileManager.default
        if fm.fileExists(atPath: stateURL.path) {
            let old = try Data(contentsOf: stateURL)
            _ = try RecoveryLogic.decode(old)
            if old == bytes { return }
            let previous = folder.appendingPathComponent(RecoveryLogic.snapshotNames[0])
            let older = folder.appendingPathComponent(RecoveryLogic.snapshotNames[1])
            if let prior = try? Data(contentsOf: previous), (try? RecoveryLogic.decode(prior)) != nil { try writeProtected(prior, to: older) }
            try writeProtected(old, to: previous)
        }
        try writeProtected(bytes, to: stateURL)
    }
    func exportBackup() async throws -> URL {
        guard !recording, !busy else { throw LocalSpeech.failure("Najpierw zakończ nagranie lub analizę.") }
        busy = true; defer { busy = false }
        if !storageBlocked { try persist() }
        backupInProgress = true; defer { backupInProgress = false }
        let source = folder
        return try await Task.detached(priority: .utility) { try BackupArchive.export(folder: source) }.value
    }
    var hasPreRestoreCopy: Bool { FileManager.default.fileExists(atPath: BackupRestore.rollbackURL(folder).path) }
    func exportPreRestoreCopy() async throws -> URL {
        guard !busy, !recording, hasPreRestoreCopy else { throw LocalSpeech.failure("Brak kopii lub trwa nagranie.") }
        let source = BackupRestore.rollbackURL(folder)
        busy = true; backupInProgress = true; defer { busy = false; backupInProgress = false }
        return try await Task.detached(priority: .utility) { try BackupArchive.export(folder: source) }.value
    }
    func deletePreRestoreCopy() throws {
        guard !busy, !recording, !storageBlocked, hasPreRestoreCopy else { throw LocalSpeech.failure("Nie można teraz usunąć kopii.") }
        try FileManager.default.removeItem(at: BackupRestore.rollbackURL(folder)); recoveryStatus = "Usunięto kopię sprzed importu."
    }
    func restoreBackup(_ source: URL) async throws {
        guard !busy, !recording, !backupInProgress, !hasPreRestoreCopy else { throw LocalSpeech.failure("Zakończ nagranie/analizę i zabezpiecz wcześniejszą kopię sprzed importu.") }
        if !storageBlocked { try persist() }
        guard !FileManager.default.fileExists(atPath: journalURL.path) else { throw LocalSpeech.failure("Najpierw odzyskaj otwartą sesję nagrania.") }
        stopPlayback(); stopSpokenOutput()
        busy = true; backupInProgress = true; defer { busy = false; backupInProgress = false }
        let scoped = source.startAccessingSecurityScopedResource(); defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let stage = folder.deletingLastPathComponent().appendingPathComponent("Jara-import-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: stage) }
        let imported = try await Task.detached(priority: .utility) { try BackupRestore.unpack(source, to: stage) }.value
        let oldIDs = data.tasks.flatMap { CommandCenterLogic.reminderIDs($0.id) }
        do { try BackupRestore.install(stage, at: folder) }
        catch { if !FileManager.default.fileExists(atPath: folder.path) { storageBlocked = true }; throw error }
        data = imported; storageBlocked = false; journal = nil; drafts = []; review = false; assistantReview = false; assistantInput = ""
        restoreGeneration = UUID(); recoveryStatus = "Przywrócono kopię. Poprzednie dane zachowano osobno w Bezpieczeństwie danych."
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: oldIDs); center.removeDeliveredNotifications(withIdentifiers: oldIDs)
        for task in imported.tasks where !CommandCenterLogic.reminders(task, now: Date()).isEmpty { await scheduleReminder(task) }
        await refreshDailyBrief()
    }
    func saveQuickNote(_ proposed: PersonalNote) -> Bool {
        guard !busy, !recording, !storageBlocked else { return false }
        var note = proposed; note.updated = Date()
        let old = data.personalNotes; data.personalNotes = (old ?? []) + [note]
        do { try persist(); return true }
        catch { data.personalNotes = old; message = "Nie zapisano notatki: \(error.localizedDescription)"; return false }
    }
    func save() {
        do { try persist() }
        catch { message = "Nie udało się zapisać danych: \(error.localizedDescription)" }
    }
    func url(_ c: Conversation) -> URL { folder.appendingPathComponent(c.file) }
    func start(voice: Bool = false) async {
        guard !recording, !busy, !storageBlocked else { return }
        guard journal == nil, !FileManager.default.fileExists(atPath: journalURL.path) else { message = "Pozostał dziennik poprzedniego nagrania. Uruchom ponownie JARĘ, aby odzyskać fragmenty."; return }
        busy = true; defer { busy = false }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { message = "Włącz mikrofon w Ustawieniach iPhone’a."; return }
        stopPlayback()
        speaker.stopSpeaking(at: .immediate)
        segments = []; recordingGaps = 0; interrupted = false
        let newJournal = RecordingJournal(started: Date(), voice: voice)
        do { try writeJournal(newJournal) }
        catch { message = "Nie można zabezpieczyć nagrania: \(error.localizedDescription)"; return }
        voiceMode = voice; started = newJournal.started; recording = true
        resumeRecording()
        retryTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 2_000_000_000) } catch { return }
                guard let self, self.recording else { return }
                if self.recorder?.isRecording != true {
                    self.suspendRecording(); self.resumeRecording()
                }
            }
        }
    }
    private func suspendRecording() {
        guard recording else { return }
        if microphoneLive {
            recordingGaps += 1
            if var current = journal {
                current.gaps = recordingGaps
                do { try writeJournal(current) } catch { recoveryStatus = "Nie zapisano informacji o przerwie." }
            }
        }
        microphoneLive = false
        let old = recorder; recorder = nil; old?.stop()
        recordingStatus = "Przerwa w nagrywaniu — oczekiwanie na mikrofon"
    }
    private func resumeRecording() {
        guard recording, !interrupted, recorder?.isRecording != true else { return }
        recordingStatus = "Wznawianie nagrywania…"
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let c = Conversation(date: started ?? Date(), file: "\(UUID().uuidString).m4a", isCommand: voiceMode)
            let r = try AVAudioRecorder(url: url(c), settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
            r.delegate = self
            guard r.prepareToRecord() else { throw LocalSpeech.failure("Nie przygotowano nagrywania") }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url(c).path)
            guard var current = journal else { throw LocalSpeech.failure("Brak dziennika nagrywania") }
            current.parts.append(c); current.gaps = recordingGaps
            try writeJournal(current)
            guard r.record() else {
                r.stop()
                current.parts.removeAll { $0.id == c.id }; try writeJournal(current)
                try? FileManager.default.removeItem(at: url(c))
                throw LocalSpeech.failure("Mikrofon niedostępny")
            }
            recorder = r; segments.append(c); microphoneLive = true; recordingStatus = "Nagrywanie trwa"
        } catch { recordingStatus = "Brak dostępu do mikrofonu — ponawiam próbę" }
    }
    @discardableResult func stop() async -> Conversation? {
        guard recording else { return nil }
        recording = false; microphoneLive = false; started = nil; voiceMode = false
        retryTask?.cancel(); retryTask = nil
        let old = recorder; recorder = nil; old?.stop()
        let parts = segments; segments = []; interrupted = false
        var mergeOutput: URL?
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        busy = true; defer { busy = false }
        guard let first = parts.first else {
            if journal?.parts.isEmpty == true { clearJournal() }
            message = "Nie udało się uzyskać dostępu do mikrofonu. Nie zapisano nagrania."; return nil
        }
        if parts.count == 1 {
            var single = first; single.recordingGaps = recordingGaps; data.conversations.insert(single, at: 0)
            do { try persist(); clearJournal(); return single }
            catch { message = "Nagranie zachowano na dysku, lecz nie zapisano indeksu: \(error.localizedDescription)"; return nil }
        }
        // Keep originals until the merged file and index are durably saved.
        do {
            let composition = AVMutableComposition()
            guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw LocalSpeech.failure("Brak ścieżki audio") }
            var cursor = CMTime.zero
            for part in parts {
                let asset = AVURLAsset(url: url(part))
                let duration = try await asset.load(.duration)
                guard duration.seconds.isFinite, duration.seconds > 0, let source = try await asset.loadTracks(withMediaType: .audio).first else { throw LocalSpeech.failure("Nieczytelny fragment") }
                try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: source, at: cursor)
                cursor = CMTimeAdd(cursor, duration)
            }
            var merged = first; merged.file = "\(UUID().uuidString).m4a"; merged.recordingGaps = recordingGaps
            guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else { throw LocalSpeech.failure("Brak eksportera") }
            if var current = journal { current.pendingMerge = merged.file; try writeJournal(current) }
            mergeOutput = url(merged); export.outputURL = mergeOutput; export.outputFileType = .m4a
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in export.exportAsynchronously { c.resume() } }
            guard export.status == .completed else { throw export.error ?? LocalSpeech.failure("Nie połączono fragmentów") }
            let previousSources = data.mergedSourceFiles
            data.mergedSourceFiles = Array(Set(previousSources ?? []).union(parts.map(\.file))).sorted()
            data.conversations.insert(merged, at: 0)
            do { try persist() } catch { data.conversations.removeAll { $0.id == merged.id }; data.mergedSourceFiles = previousSources; throw error }
            for part in parts { try? FileManager.default.removeItem(at: url(part)) }
            clearJournal()
            return merged
        } catch {
            if let mergeOutput { try? FileManager.default.removeItem(at: mergeOutput) }
            let recovered = parts.enumerated().map { index, part -> Conversation in
                var c = part; c.recoveredSession = journal?.id; c.recoveredPart = index + 1; c.recordingGaps = recordingGaps; return c
            }
            data.conversations.insert(contentsOf: recovered, at: 0)
            do { try persist(); clearJournal() }
            catch { recoveryStatus = "Nie zapisano indeksu fragmentów; dziennik zachowano." }
            message = "Nie połączono nagrania. Zachowano wszystkie fragmenty osobno w Rozmowach."
            return nil
        }
    }
    func stopAndAnalyze() async { if let c = await stop() { await transcribe(c) } }
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            if self.recording, self.recorder === recorder { self.suspendRecording(); self.resumeRecording() }
        }
    }
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            if self.recording, self.recorder === recorder { self.suspendRecording() }
        }
    }
    func play(_ c: Conversation) {
        guard !recording, !busy else { return }
        speaker.stopSpeaking(at: .immediate)
        if playing == c.id { stopPlayback(); return }
        stopPlayback()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url(c)); p.delegate = self; player = p
            guard p.play() else { throw NSError(domain: "Jara", code: 3, userInfo: [NSLocalizedDescriptionKey: "Nie można odtworzyć pliku"]) }
            playing = c.id
        } catch { stopPlayback(); message = error.localizedDescription }
    }
    func playSample(_ c: Conversation, slice: SpeechSlice) {
        guard !recording, !busy, slice.start.isFinite, slice.end.isFinite, slice.end > slice.start else { return }
        stopPlayback(); speaker.stopSpeaking(at: .immediate)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url(c))
            guard slice.start >= 0, slice.start < p.duration else { throw LocalSpeech.failure("Fragment poza nagraniem.") }
            p.delegate = self; p.currentTime = slice.start; player = p
            guard p.play() else { throw LocalSpeech.failure("Nie można odtworzyć próbki.") }
            playing = c.id
            sampleStop = Task { @MainActor [weak self] in
                do { try await Task.sleep(nanoseconds: UInt64(min(p.duration - slice.start, slice.end - slice.start) * 1_000_000_000)) } catch { return }
                if self?.player === p { self?.stopPlayback() }
            }
        } catch { stopPlayback(); message = error.localizedDescription }
    }
    func stopPlayback() { sampleStop?.cancel(); sampleStop = nil; player?.stop(); player = nil; playing = nil }
    func suggestSpeakerGroups(_ c: Conversation, slices: [SpeechSlice]) async throws -> [SpeechSlice] {
        guard !busy, !recording, slices.count <= 2500 else { throw MeetingAnalysis.error("Nie można teraz analizować próbek lub jest ich za dużo (limit 2500).") }
        stopPlayback(); speaker.stopSpeaking(at: .immediate); busy = true
        defer { busy = false }
        let file = url(c)
        return try await Task.detached(priority: .utility) { try LocalSpeakerGrouping.suggest(url: file, slices: slices) }.value
    }
    func saveMeetingSource(_ edited: Conversation) throws {
        guard !busy, !recording, let i = data.conversations.firstIndex(where: { $0.id == edited.id }) else { throw MeetingAnalysis.error("Nie można teraz zapisać rozmowy.") }
        let old = data.conversations[i]
        data.conversations[i].speakerSlices = edited.speakerSlices
        data.conversations[i].participantNames = edited.participantNames
        data.conversations[i].plannedMeetingID = edited.plannedMeetingID
        do { try persist() } catch { data.conversations[i] = old; throw error }
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in if self.player === player { self.stopPlayback() } } }
    func updateText(_ id: UUID, _ text: String) { if let i = data.conversations.firstIndex(where: {$0.id == id}) { data.conversations[i].text = text; save() } }
    func pauseTranscription() {
        guard processingID != nil else { return }
        pauseRequested = true
        processingStatus = "Wstrzymywanie po bieżącym fragmencie…"
        localSpeech.cancelApple()
    }
    func resetTranscription(_ id: UUID) {
        guard !busy, let i = data.conversations.firstIndex(where: {$0.id == id}) else { return }
        data.conversations[i].transcriptProgress = nil; data.conversations[i].speakerSlices = nil; save()
    }
    func transcribe(_ c: Conversation, forNote: Bool = false) async {
        guard !recording, !busy, let index = data.conversations.firstIndex(where: {$0.id == c.id}) else { return }
        if data.conversations[index].transcriptProgress?.finished == true {
            if forNote { return }
            if c.isCommand == true { analyze(data.conversations[index].text, voice: true, base: c.date) } else { tab = 1; message = "Transkrypcja gotowa. Otwórz rozmowę i przekaż tekst do ChatGPT." }; return
        }
        busy = true; processingID = c.id; pauseRequested = false; stopPlayback(); speaker.stopSpeaking(at: .immediate)
        processingStatus = "Przygotowywanie nagrania…"
        let chosen = engine
        let idleBefore = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer { localSpeech.release(); busy = false; processingID = nil; pauseRequested = false; processingStatus = ""; UIApplication.shared.isIdleTimerDisabled = idleBefore }
        let asset = AVURLAsset(url: url(c))
        do {
            let duration = try await asset.load(.duration).seconds
            guard duration.isFinite, duration > 0 else { throw LocalSpeech.failure("Plik nie zawiera poprawnego dźwięku.") }
            var progress = data.conversations[index].transcriptProgress ?? TranscriptProgress(duration: duration)
            guard abs(progress.duration-duration) < 0.1 else { throw LocalSpeech.failure("Długość pliku zmieniła się. Wybierz rozpoczęcie od nowa.") }
            data.conversations[index].transcriptProgress = progress; try persist()
            processingStatus = chosen == .whisper ? "Przygotowywanie Whispera (pierwsze użycie może pobrać model)…" : "Przygotowywanie lokalnego rozpoznawania Apple…"
            try await localSpeech.prepare(chosen)
            while !progress.finished && !pauseRequested {
                // iOS may suspend computation in the background. Resume from the saved checkpoint.
                if UIApplication.shared.applicationState == .background { break }
                let (offset, seconds) = progress.interval(at: progress.next)
                let temp = FileManager.default.temporaryDirectory.appendingPathComponent("jara-part-\(UUID().uuidString).m4a")
                processingStatus = "Fragment \(progress.next+1) z \(progress.total)"
                defer { try? FileManager.default.removeItem(at: temp) }
                try await LocalSpeech.export(asset, start: offset, duration: seconds, to: temp)
                if pauseRequested { break }
                var result: String?
                for attempt in 0..<3 {
                    if pauseRequested { break }
                    do { result = try await localSpeech.recognize(temp, engine: chosen); break }
                    catch {
                        if pauseRequested { break }
                        if attempt == 2 { throw error }
                        processingStatus = "Ponawianie fragmentu \(progress.next+1) (\(attempt+2)/3)…"
                        try await Task.sleep(nanoseconds: UInt64(attempt+1)*1_000_000_000)
                        if chosen == .apple && !pauseRequested { try await localSpeech.prepare(chosen) }
                    }
                }
                guard let result else { break }
                // Keep silence/no-speech intervals in the checkpoint; never silently drop a failed fragment.
                let timed = IntelligentMeetingLogic.timedSlices(localSpeech.lastWords, offset: offset, duration: seconds)
                if !timed.isEmpty { progress.timedSlices = (progress.timedSlices ?? []) + timed }
                progress.append(result.trimmingCharacters(in: .whitespacesAndNewlines), engine: chosen)
                guard let i = data.conversations.firstIndex(where: {$0.id == c.id}) else { return }
                let previous = data.conversations[i]
                data.conversations[i].transcriptProgress = progress
                if progress.finished { data.conversations[i].text = progress.text; data.conversations[i].speakerSlices = nil }
                do { try persist() } catch { data.conversations[i] = previous; throw error }
            }
            if progress.finished {
                busy = false
                if forNote { return }
                if c.isCommand == true { analyze(progress.text, voice: true, base: c.date) }
                else { tab = 1; message = "Transkrypcja gotowa. Otwórz rozmowę i przekaż tekst do ChatGPT." }
            } else { message = "Analiza wstrzymana. Zapisano \(progress.next) z \(progress.total) fragmentów. Otwórz rozmowę i wybierz Wznów transkrypcję." }
        } catch {
            if pauseRequested { message = "Analiza wstrzymana. Dotychczasowy postęp jest zapisany." }
            else { message = "Transkrypcja: \(error.localizedDescription). Wznów od ostatniego zapisanego fragmentu lub zmień silnik w Więcej." }
        }
    }
    func stopSpokenOutput() { speaker.stopSpeaking(at: .immediate) }
    func speak(_ text: String) {
        guard spokenReplies, !recording else { return }
        speaker.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "pl-PL")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        speaker.speak(u)
    }
    func readTasks(today: Bool = false, selection: [Todo]? = nil) {
        let items = (selection ?? data.tasks).filter { !$0.done && (!today || ($0.due.map { Calendar.current.isDateInToday($0) } ?? false)) }
        if items.isEmpty { speak("Nie masz otwartych zadań" + (today ? " na dziś." : ".")); return }
        speak("Masz \(items.count) otwartych zadań. " + items.prefix(15).map { task in
            task.title + (task.due.map { ", termin " + $0.formatted(date: .abbreviated, time: task.dateOnly == true ? .omitted : .shortened) } ?? "")
        }.joined(separator: ". ") + (items.count > 15 ? ". Pozostałe zadania są na liście." : "."))
    }
    func analyze(_ text: String, voice: Bool = false, base: Date = Date()) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { message = "Brak tekstu do analizy."; return }
        if voice {
            switch TaskParser.intent(text) {
            case .tasks: todayOnly = false; taskFilterReset += 1; tab = 2; readTasks(); return
            case .today: todayOnly = true; taskFilterReset += 1; tab = 2; readTasks(today: true); return
            case .conversations: tab = 1; speak("Otwieram historię rozmów."); return
            case .add: assistantInput = text; assistantReview = true; return
            }
        }
        drafts = TaskParser.drafts(text, voice: voice, base: base).filter { d in
            !data.tasks.contains { t in TaskParser.fold(t.title) == TaskParser.fold(d.title) && t.due == d.due }
        }
        if drafts.isEmpty { message = "Nie znaleziono nowych zadań. Możesz poprawić transkrypcję i ponowić analizę." } else { review = true; if voice { speak("Mam propozycje zadań. Sprawdź tytuły i terminy.") } }
    }
    func saveDrafts() async {
        let chosen = drafts.filter { $0.selected && !TaskParser.clean($0.title).isEmpty }
        review = false; drafts = []
        for d in chosen { await addTask(TaskParser.clean(d.title), due: d.due, dateOnly: d.dateOnly, priority: d.priority, source: .voice) }
        todayOnly = false; tab = 2; speak("Zakończono zapisywanie wybranych zadań.")
    }
    @discardableResult func addTask(_ title: String, due: Date?, dateOnly: Bool = false, priority: TaskPriority = .normal, source: TaskSource = .manual, leadHours: Double? = nil, owner: String? = nil, waitingSince: Date? = nil, followUp: Date? = nil, projectID: UUID? = nil, repeatRule: TaskRepeat? = nil) async -> UUID? {
        if let existing = data.tasks.first(where: { TaskParser.fold($0.title) == TaskParser.fold(title) && $0.due == due && !$0.done && $0.projectID == projectID && $0.owner == owner }) { return existing.id }
        let t = Todo(title: title, due: due, dateOnly: dateOnly, priority: priority, createdAt: Date(), source: source, leadHours: leadHours, owner: owner, waitingSince: waitingSince, followUp: followUp, projectID: projectID, repeatRule: due == nil ? nil : repeatRule); data.tasks.append(t)
        do { try persist() } catch { data.tasks.removeAll { $0.id == t.id }; message = "Nie zapisano zadania: \(error.localizedDescription)"; return nil }
        await scheduleReminder(t)
        return t.id
    }
    func saveDailyBrief(_ settings: DailyBriefSettings) async -> Bool {
        guard settings.valid else { return false }
        let old = data.dailyBrief; data.dailyBrief = settings
        do { try persist() } catch { data.dailyBrief = old; message = "Nie zapisano ustawień: \(error.localizedDescription)"; return false }
        return await refreshDailyBrief(requestPermission: true)
    }
    @discardableResult func refreshDailyBrief(requestPermission: Bool = false) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = data.dailyBrief ?? DailyBriefSettings()
        center.removePendingNotificationRequests(withIdentifiers: ActiveAssistantLogic.slotIDs)
        center.removeDeliveredNotifications(withIdentifiers: ActiveAssistantLogic.slotIDs)
        let slots = ActiveAssistantLogic.slots(settings)
        guard !slots.isEmpty else { return true }
        do {
            if requestPermission {
                guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { message = "Ustawienia zapisane, ale powiadomienia są wyłączone."; return false }
            } else {
                let status = (await center.notificationSettings()).authorizationStatus
                guard status == .authorized || status == .provisional || status == .ephemeral else { return false }
            }
            for slot in slots {
                guard data.dailyBrief == settings else { return false }
                let content = UNMutableNotificationContent()
                content.title = slot.morning ? "JARA – plan dnia" : "JARA – podsumowanie dnia"
                content.body = slot.morning ? "Otwórz JARĘ i sprawdź aktualny plan oraz spotkania." : "Otwórz JARĘ i sprawdź wykonane zadania oraz zaległe sprawy."
                content.sound = .default
                var components = DateComponents(); components.hour = slot.hour; components.minute = slot.minute; components.weekday = slot.weekday
                try await center.add(UNNotificationRequest(identifier: slot.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)))
            }
            return true
        } catch { message = "Ustawienia zapisane. Błąd przypomnień: \(error.localizedDescription)"; return false }
    }
    func scheduleReminder(_ t: Todo) async {
        let center = UNUserNotificationCenter.current()
        let ids = CommandCenterLogic.reminderIDs(t.id)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        guard !CommandCenterLogic.reminders(t, now: Date()).isEmpty else { return }
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { message = "Zadanie zapisane, ale powiadomienia są wyłączone."; return }
            guard let current = data.tasks.first(where: { $0.id == t.id }) else { return }
            for reminder in CommandCenterLogic.reminders(current, now: Date()) {
                let content = UNMutableNotificationContent(); content.title = reminder.title; content.body = reminder.body; content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminder.date.timeIntervalSinceNow), repeats: false)
                try await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
                // An edit or deletion may have occurred during the system call.
                let stillValid = data.tasks.first(where: { $0.id == t.id }).map { CommandCenterLogic.reminders($0, now: Date()).contains(reminder) } ?? false
                if !stillValid { center.removePendingNotificationRequests(withIdentifiers: [reminder.id]) }
            }
        } catch { message = "Zadanie zapisane. Błąd przypomnienia: \(error.localizedDescription)" }
    }
    func commitMeeting(result: MeetingResult, drafts: [MeetingDraft], conversation: Conversation, agenda: [AgendaReview] = []) async throws {
        guard !busy, !recording, result.meeting_id == conversation.id, data.conversations.contains(where: { $0.id == conversation.id }) else { throw MeetingAnalysis.error("Nie można teraz zapisać spotkania.") }
        let before = data
        let plan = MeetingAnalysis.commitPlan(result: result, drafts: drafts, conversation: conversation, stored: before, agenda: agenda)
        data = plan.0
        do { try persist() } catch { data = before; throw error }
        for task in plan.1 { await scheduleReminder(task) }
    }
    func photoURL(_ file: String) -> URL? {
        guard file == URL(fileURLWithPath: file).lastPathComponent, file.hasPrefix("photo-"), file.hasSuffix(".jpg") else { return nil }
        return folder.appendingPathComponent(file)
    }
    func commitPhoto(drafts: [MeetingDraft], id: UUID, date: Date, images: [Data], text: String) async throws -> Int {
        guard !recording, !busy else { throw MeetingAnalysis.error("Zakończ nagrywanie lub transkrypcję.") }
        let files = images.map { _ in "photo-" + UUID().uuidString + ".jpg" }
        let before = data
        let plan = PhotoTaskLogic.plan(drafts: drafts, stored: before, id: id, date: date, files: files, text: text, source: images.isEmpty ? .text : .photo)
        guard !plan.1.isEmpty else { return 0 }
        var written: [URL] = []
        do {
            for (file, bytes) in zip(files, images) {
                guard let url = photoURL(file) else { throw MeetingAnalysis.error("Błąd nazwy zdjęcia.") }
                try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); written.append(url)
            }
            data = plan.0; try persist()
        } catch { data = before; for url in written { try? FileManager.default.removeItem(at: url) }; throw error }
        for task in plan.1 { await scheduleReminder(task) }
        return plan.1.count
    }
    func updateTask(_ proposed: Todo, management: Bool = false) async -> Bool {
        var edited = proposed
        guard let i = data.tasks.firstIndex(where: { $0.id == edited.id }) else { return false }
        let before = data.tasks[i]
        if !management {
            edited.checklist = before.checklist; edited.prerequisiteIDs = before.prerequisiteIDs
            edited.projectStartedAt = before.projectStartedAt; edited.plannedStart = before.plannedStart; edited.workSessions = before.workSessions
        }
        let startsTimer = (edited.workSessions ?? []).contains { $0.end == nil } && !(before.workSessions ?? []).contains { $0.end == nil }
        if startsTimer && data.tasks.contains(where: { $0.id != edited.id && ($0.workSessions ?? []).contains { $0.end == nil } }) { message = "Trwa już inny licznik pracy."; return false }
        let added = Set(edited.prerequisiteIDs ?? []).subtracting(before.prerequisiteIDs ?? [])
        guard added.allSatisfy({ ProjectManagementLogic.canAdd($0, to: edited.id, in: data.tasks) }) else { message = "Zależność jest niedostępna lub tworzy cykl."; return false }
        if !before.done && edited.done && !ProjectManagementLogic.blockers(edited, in: data.tasks).isEmpty { message = "Najpierw zakończ zadania blokujące lub zmień zależności."; return false }
        if edited.done || edited.isWaiting || !ProjectManagementLogic.blockers(edited, in: data.tasks).isEmpty { ProjectManagementLogic.stopTimer(&edited, now: Date()) }
        if before.done != edited.done { edited.completedAt = edited.done ? Date() : nil } else { edited.completedAt = before.completedAt }
        let previousTasks = data.tasks
        // The successor and completion are committed together; reopening cannot create a duplicate.
        edited.nextOccurrenceID = before.nextOccurrenceID
        if edited.due != before.due || edited.repeatRule != before.repeatRule { edited.repeatAnchorDay = nil }
        if edited.due == nil { edited.repeatRule = nil; edited.repeatAnchorDay = nil }
        let successor = !before.done && edited.done ? ActiveAssistantLogic.next(edited, now: Date()) : nil
        if let successor { edited.nextOccurrenceID = successor.id }
        data.tasks[i] = edited
        if let successor { data.tasks.append(successor) }
        // Reopening a prerequisite can block another task while its timer is running.
        let blockedIDs = Set(data.tasks.filter { !$0.done && !ProjectManagementLogic.blockers($0, in: data.tasks).isEmpty }.map(\.id))
        for j in data.tasks.indices where blockedIDs.contains(data.tasks[j].id) { ProjectManagementLogic.stopTimer(&data.tasks[j], now: Date()) }
        do { try persist() } catch { data.tasks = previousTasks; message = "Nie zapisano zmian: \(error.localizedDescription)"; return false }
        if before.title != edited.title || before.due != edited.due || before.dateOnly != edited.dateOnly || before.done != edited.done || before.owner != edited.owner || before.waitingSince != edited.waitingSince || before.followUp != edited.followUp || before.leadHours != edited.leadHours {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [edited.id.uuidString])
            await scheduleReminder(edited)
        }
        if let successor { await scheduleReminder(successor) }
        return true
    }
    func applyAssistant(_ plan: AssistantPlan) async throws {
        guard !recording, !busy, !storageBlocked, !backupInProgress else { throw AssistantLogic.fail("Zakończ nagranie lub analizę przed wykonaniem polecenia.") }
        if let before = plan.before, !AssistantLogic.unchanged(before, tasks: data.tasks) { throw AssistantLogic.fail("Zadanie zmieniło się od przygotowania propozycji. Przygotuj ponownie.") }
        if let note = plan.note {
            let old = data.personalNotes
            data.personalNotes = (old ?? []) + [note]
            do { try persist() } catch { data.personalNotes = old; throw error }
        } else if let after = plan.after {
            if plan.action == .add {
                guard !data.tasks.contains(where: { !$0.done && TaskParser.fold($0.title) == TaskParser.fold(after.title) && $0.due == after.due }) else { throw AssistantLogic.fail("Takie zadanie już istnieje.") }
                guard await addTask(after.title, due: after.due, dateOnly: after.dateOnly == true, source: .text) != nil else { throw AssistantLogic.fail("Nie zapisano zadania.") }
            } else if !(await updateTask(after)) { throw AssistantLogic.fail("Nie zapisano zmiany.") }
        } else { throw AssistantLogic.fail("Brak czynności do wykonania.") }
    }
    func toggle(_ t: Todo) {
        guard var current = data.tasks.first(where: { $0.id == t.id }) else { return }
        current.done.toggle()
        Task { await updateTask(current) }
    }
    func deleteTask(_ t: Todo) { deleteTasks(ids: [t.id]) }
    func deleteTasks(ids: Set<UUID>, completedOnly: Bool = false) {
        let before = data.tasks
        let plan = WorkspaceLogic.deleting(before, ids: ids, completedOnly: completedOnly)
        guard !plan.removed.isEmpty else { return }
        data.tasks = plan.kept
        let blockedIDs = Set(data.tasks.filter { !$0.done && !ProjectManagementLogic.blockers($0, in: data.tasks).isEmpty }.map(\.id))
        for i in data.tasks.indices where blockedIDs.contains(data.tasks[i].id) { ProjectManagementLogic.stopTimer(&data.tasks[i], now: Date()) }
        do { try persist() } catch { data.tasks = before; message = "Nie usunięto zadań: \(error.localizedDescription)"; return }
        let identifiers = plan.removed.flatMap { CommandCenterLogic.reminderIDs($0.id) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
        for file in Set(plan.removed.flatMap { $0.photoOrigin?.files ?? [] }) where !data.tasks.contains(where: { $0.photoOrigin?.files.contains(file) == true }) {
            if let url = photoURL(file) { try? FileManager.default.removeItem(at: url) }
        }
    }
    @discardableResult func appendChat(_ entry: JaraChatMessage) -> Bool {
        let before = data.chatHistory
        data.chatHistory = (before ?? []) + [entry]
        do { try persist(); return true } catch { data.chatHistory = before; message = "Nie zapisano wiadomości: \(error.localizedDescription)"; return false }
    }
    func clearChat() {
        let before = data.chatHistory
        data.chatHistory = []
        do { try persist() } catch { data.chatHistory = before; message = "Nie usunięto historii: \(error.localizedDescription)" }
    }

}

@main struct JaraApp: App {
    @StateObject private var store = JaraStore()
    @StateObject private var ai = ChatGPTConnection()
    var body: some Scene { WindowGroup { ProtectedRoot().environmentObject(store).environmentObject(ai).preferredColorScheme(.dark) } }
}
struct RootView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        TabView(selection: $s.tab) {
            NavigationStack { CommandCenterView().modifier(QuickAddModifier()) }.tabItem { Label("Dzisiaj", systemImage: "sun.max") }.tag(0)
            NavigationStack { LibraryView().modifier(QuickAddModifier()) }.tabItem { Label("Rozmowy", systemImage: "waveform") }.tag(1)
            NavigationStack { TasksView().modifier(QuickAddModifier()) }.tabItem { Label("Zadania", systemImage: "checklist") }.tag(2)
            NavigationStack { MeetingsView().modifier(QuickAddModifier()) }.tabItem { Label("Spotkania", systemImage: "person.2") }.tag(4)
            NavigationStack { SettingsView().modifier(QuickAddModifier()) }.tabItem { Label("Więcej", systemImage: "gearshape") }.tag(3)
        }.allowsHitTesting(!s.backupInProgress).tint(.mint).sheet(isPresented: $s.review) { DraftReviewView() }.sheet(isPresented: $s.assistantReview) { NavigationStack { PersonalAssistantView(input: s.assistantInput).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { s.assistantReview = false } } } } }.alert("JARA", isPresented: Binding(get: { !s.message.isEmpty }, set: { if !$0 { s.message = "" } })) { Button("OK") { s.message = "" } } message: { Text(s.message) }
    }
}
struct RecordView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Twoja osobista asystentka").foregroundStyle(.secondary)
                if !s.recoveryStatus.isEmpty { Label(s.recoveryStatus, systemImage: "exclamationmark.shield").font(.footnote).foregroundStyle(.orange) }
                if s.storageBlocked { Text("Zapis danych zablokowany. Otwórz Więcej → Bezpieczeństwo danych i wyeksportuj kopię.").foregroundStyle(.red) }
                VStack(spacing: 20) {
                    Image(systemName: s.recording ? "waveform" : "mic.circle").font(.system(size: 66)).foregroundStyle(s.recording ? .red : .mint)
                    Text(s.recording ? (s.microphoneLive ? (s.voiceMode ? "Słucham polecenia" : "Nagrywanie trwa") : s.recordingStatus) : "Gotowa do słuchania").font(.title2.bold())
                    if s.recording && s.recordingGaps > 0 { Text("Przerwy mikrofonu: \(s.recordingGaps)").foregroundStyle(.orange) }
                    if let started = s.started { Text(started, style: .timer).font(.system(size: 42, weight: .semibold, design: .monospaced)) }
                    Button { if s.recording { Task { await s.stopAndAnalyze() } } else { Task { await s.start() } } } label: { Label(s.recording ? (s.voiceMode ? "Zakończ i analizuj" : "Zakończ i transkrybuj") : "Rozpocznij nagrywanie", systemImage: s.recording ? "stop.fill" : "mic.fill").frame(maxWidth: .infinity).padding(10) }.buttonStyle(.borderedProminent).tint(s.recording ? .red : .mint).disabled(s.busy || s.storageBlocked)
                    if s.recording && !s.voiceMode { Button("Zakończ tylko z zapisem") { Task { await s.stop() } }.disabled(s.busy) }
                    if !s.recording { Button { Task { await s.start(voice: true) } } label: { Label("Polecenie głosowe", systemImage: "mic.badge.plus").frame(maxWidth: .infinity).padding(8) }.buttonStyle(.bordered).disabled(s.busy || s.storageBlocked) }
                    if s.busy { AnalysisProgressView() }
                    Text("Po rozpoczęciu możesz zablokować ekran. Nagranie jest zapisywane lokalnie.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: .infinity).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24))
                Text("Powiedz np. Jara, dodaj zadanie: zadzwonić jutro o 10 do dostawcy. Możesz też powiedzieć: Pokaż zadania.").font(.footnote).foregroundStyle(.secondary)
                HStack { stat("Rozmowy", s.data.conversations.count); stat("Otwarte zadania", s.data.tasks.filter{ !$0.done }.count) }
                NavigationLink { JaraChatView() } label: { Label("Porozmawiaj z Jarą", systemImage: "bubble.left.and.bubble.right").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                Text("Nagrywanie tylko po Twoim poleceniu i za wiedzą rozmówców.").font(.footnote).foregroundStyle(.secondary)
            }.padding()
        }.navigationTitle("JARA AI")
    }
    func stat(_ label: String, _ count: Int) -> some View { VStack(alignment: .leading) { Text("\(count)").font(.largeTitle.bold()); Text(label).font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading).padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16)) }
}
struct LibraryView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        List { if s.data.conversations.isEmpty { Text("Nie masz jeszcze nagrań.").foregroundStyle(.secondary) }; ForEach(s.data.conversations) { c in NavigationLink { ConversationView(id: c.id) } label: { VStack(alignment: .leading) { Text(c.date.formatted(date: .abbreviated, time: .shortened)); Text(c.text.isEmpty ? (c.isCommand == true ? "Polecenie głosowe" : "Nagranie lokalne") : c.text).lineLimit(2).font(.caption).foregroundStyle(.secondary) } } } }.navigationTitle("Rozmowy")
    }
}
struct ConversationView: View {
    @EnvironmentObject var s: JaraStore
    let id: UUID
    @State private var resetConfirm = false
    @State private var note: PersonalNote?
    var body: some View {
        if let c = s.data.conversations.first(where: {$0.id == id}) {
            Form {
                Section("Dźwięk") {
                    if let part = c.recoveredPart { Label("Odzyskany fragment \(part) · sesja \(c.recoveredSession?.uuidString.prefix(8) ?? "?")", systemImage: "shield").foregroundStyle(.orange) }
                    if let gaps = c.recordingGaps, gaps > 0 { Label("Przerwy mikrofonu: \(gaps). Brakującego dźwięku nie można odzyskać.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    Button(s.playing == id ? "Zatrzymaj odsłuch" : "Odsłuchaj") { s.play(c) }.disabled(s.recording || s.busy)
                    ShareLink(item: s.url(c)) { Label("Eksportuj nagranie", systemImage: "square.and.arrow.up") }
                    Button(c.transcriptProgress?.finished == true ? "Transkrypcja gotowa" : c.transcriptProgress == nil ? "Transkrybuj (\(s.engine.label))" : "Wznów transkrypcję") {
                        if c.transcriptProgress == nil && !c.text.isEmpty { resetConfirm = true } else { Task { await s.transcribe(c) } }
                    }.disabled(s.busy || s.recording || c.transcriptProgress?.finished == true)
                    if s.processingID == id { AnalysisProgressView() }
                }
                if let p = c.transcriptProgress {
                    Section("Postęp transkrypcji") {
                        Text("Zapisane fragmenty: \(p.next)/\(p.total)")
                        if p.parts.contains(where: { $0.isEmpty }) { Text("Fragmenty bez rozpoznanego tekstu: \(p.parts.filter { $0.isEmpty }.count)").font(.caption).foregroundStyle(.secondary) }
                        if !p.finished { Text(p.text).font(.caption).textSelection(.enabled) }
                        Button("Rozpocznij transkrypcję od nowa", role: .destructive) { resetConfirm = true }.disabled(s.busy || s.recording)
                    }
                }
                if c.isCommand == true {
                    Section("Polecenie głosowe") { Button("Rozpoznaj polecenie") { s.analyze(c.text, voice: true, base: c.date) }.disabled(c.text.isEmpty || s.busy || s.recording) }
                } else {
                    Section("Uczestnicy i agenda") {
                        NavigationLink { SpeakerReviewView(id: id) } label: { Label("Uczestnicy, próbki głosu i plan spotkania", systemImage: "person.2.wave.2") }.disabled(s.recording || s.busy)
                    }
                    Section("Analiza spotkania w ChatGPT") {
                        NavigationLink { MeetingImportView(id: id) } label: { Label("Przekaż tekst do analizy do ChatGPT", systemImage: "square.and.arrow.up") }.disabled(c.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || s.busy || s.recording || c.transcriptProgress?.finished == false)
                        if let m = s.data.meetings?.first(where: { $0.id == id }) { NavigationLink { MeetingDetailView(id: m.id) } label: { Label("Zapisane spotkanie", systemImage: "doc.text") } }
                    }
                }
                Section("Notatka / transkrypcja") {
                    Button("Utwórz własną notatkę z tekstu") { note = PersonalNote(text: c.text) }.disabled(c.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || s.busy || s.recording)
                    TextEditor(text: Binding(get: { s.data.conversations.first(where: {$0.id == id})?.text ?? "" }, set: { s.updateText(id, $0) }))
                        .frame(minHeight: 160).disabled(s.processingID == id)
                }
            }.navigationTitle("Rozmowa").sheet(item: $note) { NoteEditor(note: $0) }
                .confirmationDialog("Usunąć zapisany postęp transkrypcji? Nagranie pozostanie. Po ukończeniu nowy tekst zastąpi poprzedni.", isPresented: $resetConfirm, titleVisibility: .visible) {
                    Button("Zacznij od nowa", role: .destructive) { s.resetTranscription(id); Task { await s.transcribe(c) } }
                    Button("Anuluj", role: .cancel) {}
                }
        } else { Text("Brak rozmowy") }
    }
}
struct DraftReviewView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        NavigationStack {
            Form {
                Section { Text("Sprawdź tytuły i terminy. Jara nie przypisuje automatycznie zadań innym osobom ani nie zgaduje godziny przypomnienia.").font(.footnote) }
                ForEach($s.drafts) { $d in
                    Section {
                        Toggle("Dodaj zadanie", isOn: $d.selected)
                        TextField("Tytuł", text: $d.title, axis: .vertical)
                        Picker("Priorytet", selection: $d.priority) { ForEach(TaskPriority.allCases) { p in Text(p.label).tag(p) } }
                        Toggle("Termin", isOn: Binding(get: { d.due != nil }, set: { v in d.due = v ? Date().addingTimeInterval(3600) : nil; d.dateOnly = false }))
                        if d.due != nil {
                            Toggle("Tylko dzień (bez przypomnienia)", isOn: $d.dateOnly)
                            DatePicker("Termin", selection: Binding(get: { d.due ?? Date() }, set: { d.due = $0 }), displayedComponents: d.dateOnly ? [.date] : [.date, .hourAndMinute])
                            if !d.dateOnly, let due = d.due, due <= Date() { Text("Termin minął — przypomnienie nie zostanie ustawione.").foregroundStyle(.orange).font(.caption) }
                        }
                        if !d.note.isEmpty { Text(d.note).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }.navigationTitle("Propozycje zadań").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { s.review = false; s.drafts = [] } }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz") { Task { await s.saveDrafts() } }.disabled(!s.drafts.contains { $0.selected && !TaskParser.clean($0.title).isEmpty }) }
            }
        }
    }
}

struct AnalysisProgressView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let id = s.processingID, let p = s.data.conversations.first(where: {$0.id == id})?.transcriptProgress {
                ProgressView(value: Double(p.next), total: Double(p.total))
                Text("\(p.next)/\(p.total) · \(Int(Double(p.next)/Double(p.total)*100))%")
            } else { ProgressView() }
            Text(s.processingStatus.isEmpty ? "Przygotowywanie…" : s.processingStatus).font(.caption)
            if s.processingID != nil { Button("Wstrzymaj analizę") { s.pauseTranscription() }.disabled(s.pauseRequested) }
        }
    }
}
struct SettingsView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        Form {
            Section("Organizacja") { NavigationLink("Pamięć JARY") { MemoryView() }; NavigationLink("Moje notatki") { NotesView() }; NavigationLink("Plan spotkań") { PlannedMeetingsView() }; NavigationLink("Projekty") { ProjectsView() }; NavigationLink("Oczekuję na") { WaitingTasksView() } }
            Section("Dane") { NavigationLink("Bezpieczeństwo danych") { BackupView() }; NavigationLink("Face ID / prywatność") { PhoneSecuritySettings() } }
            Section("Integracja z iPhonem") { NavigationLink("Kalendarz Apple") { AppleCalendarView() }; Text("W Skrótach wyszukaj JARA: notatka, notatka głosowa i pulpit dnia. Dostępność Siri i widżetu zależy od sposobu podpisania aplikacji.").font(.caption) }
            Section("Rozpoznawanie mowy") {
                Picker("Silnik", selection: $s.engine) {
                    Text(SpeechEngine.apple.label).tag(SpeechEngine.apple)
                    if LocalSpeech.whisperAvailable { Text(SpeechEngine.whisper.label).tag(SpeechEngine.whisper) }
                }.disabled(s.busy || s.recording)
                Text(LocalSpeech.whisperAvailable ? "Whisper wymaga pobrania modelu przy pierwszym użyciu. Dźwięk jest analizowany na telefonie." : "Kompilacja awaryjna: tylko Apple.").font(.caption)
                Text("Analizuj na odblokowanym ekranie. Po przerwaniu można wznowić od ostatniego zapisanego fragmentu.").font(.caption)
            }
            Section("Głos JARY") { Toggle("Odpowiedzi głosowe", isOn: $s.spokenReplies); Button("Posłuchaj głosu") { s.speak("Cześć, jestem Jara. Mogę odczytać Twoje zadania.") }.disabled(s.recording || s.busy) }
            Section("Inteligencja JARY") { NavigationLink { ChatGPTSettingsView() } label: { Label("Połącz ChatGPT (eksperyment)", systemImage: "link") }; NavigationLink { JaraChatView() } label: { Label("Porozmawiaj z Jarą", systemImage: "bubble.left.and.bubble.right") } }
            Section("JARA Native 1.3.0") { Text("Nagrania i dane lokalne. Analiza ChatGPT jest opcjonalna. Polecenia głosowe i tekstowe przygotowują propozycje do zatwierdzenia. Nagrywaj za wiedzą rozmówców i przesyłaj tylko dane, do których masz uprawnienia.") }
        }.navigationTitle("Więcej")
    }
}
