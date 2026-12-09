import SwiftUI
import AVFoundation
import Speech
import UserNotifications
import UIKit

@MainActor final class JaraStore: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var data = Stored()
    @Published var recording = false
    @Published var playing: UUID?
    @Published var started: Date?
    @Published var message = ""
    @Published var busy = false
    @Published var voiceMode = false
    @Published var drafts: [TaskDraft] = []
    @Published var review = false
    @Published var tab = 0
    @Published var todayOnly = false
    @Published var taskFilterReset = 0
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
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
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: stateURL.path) { data = try JSONDecoder().decode(Stored.self, from: Data(contentsOf: stateURL)) }
            // Recover audio files not yet indexed (e.g. unexpected app termination).
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]) where file.pathExtension == "m4a" && !data.conversations.contains(where: { $0.file == file.lastPathComponent }) {
                data.conversations.append(Conversation(date: (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date(), file: file.lastPathComponent))
            }
            data.conversations.sort { $0.date > $1.date }
            save()
        } catch { message = "Błąd odczytu danych: \(error.localizedDescription)" }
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

    func persist() throws { try JSONEncoder().encode(data).write(to: stateURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    func save() {
        do { try persist() }
        catch { message = "Nie udało się zapisać danych: \(error.localizedDescription)" }
    }
    func url(_ c: Conversation) -> URL { folder.appendingPathComponent(c.file) }
    func start(voice: Bool = false) async {
        guard !recording, !busy else { return }
        busy = true; defer { busy = false }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { message = "Włącz mikrofon w Ustawieniach iPhone’a."; return }
        stopPlayback()
        speaker.stopSpeaking(at: .immediate)
        segments = []; recordingGaps = 0; interrupted = false
        voiceMode = voice; started = Date(); recording = true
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
        if microphoneLive { recordingGaps += 1 }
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
            guard r.record() else { throw LocalSpeech.failure("Mikrofon niedostępny") }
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
        guard let first = parts.first else { message = "Nie udało się uzyskać dostępu do mikrofonu."; return nil }
        if parts.count == 1 { var single = first; single.recordingGaps = recordingGaps; data.conversations.insert(single, at: 0); save(); return single }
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
            mergeOutput = url(merged); export.outputURL = mergeOutput; export.outputFileType = .m4a
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in export.exportAsynchronously { c.resume() } }
            guard export.status == .completed else { throw export.error ?? LocalSpeech.failure("Nie połączono fragmentów") }
            data.conversations.insert(merged, at: 0)
            do { try persist() } catch { data.conversations.removeAll { $0.id == merged.id }; throw error }
            for part in parts { try? FileManager.default.removeItem(at: url(part)) }
            return merged
        } catch {
            if let mergeOutput { try? FileManager.default.removeItem(at: mergeOutput) }
            data.conversations.insert(contentsOf: parts, at: 0); save()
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
    func stopPlayback() { player?.stop(); player = nil; playing = nil }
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
        data.conversations[i].transcriptProgress = nil; save()
    }
    func transcribe(_ c: Conversation) async {
        guard !recording, !busy, let index = data.conversations.firstIndex(where: {$0.id == c.id}) else { return }
        if data.conversations[index].transcriptProgress?.finished == true {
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
                progress.append(result.trimmingCharacters(in: .whitespacesAndNewlines), engine: chosen)
                guard let i = data.conversations.firstIndex(where: {$0.id == c.id}) else { return }
                let previous = data.conversations[i]
                data.conversations[i].transcriptProgress = progress
                if progress.finished { data.conversations[i].text = progress.text }
                do { try persist() } catch { data.conversations[i] = previous; throw error }
            }
            if progress.finished {
                busy = false
                if c.isCommand == true { analyze(progress.text, voice: true, base: c.date) }
                else { tab = 1; message = "Transkrypcja gotowa. Otwórz rozmowę i przekaż tekst do ChatGPT." }
            } else { message = "Analiza wstrzymana. Zapisano \(progress.next) z \(progress.total) fragmentów. Otwórz rozmowę i wybierz Wznów transkrypcję." }
        } catch {
            if pauseRequested { message = "Analiza wstrzymana. Dotychczasowy postęp jest zapisany." }
            else { message = "Transkrypcja: \(error.localizedDescription). Wznów od ostatniego zapisanego fragmentu lub zmień silnik w Więcej." }
        }
    }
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
            case .add: break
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
    @discardableResult func addTask(_ title: String, due: Date?, dateOnly: Bool = false, priority: TaskPriority = .normal, source: TaskSource = .manual, leadHours: Double? = nil) async -> UUID? {
        if let existing = data.tasks.first(where: { TaskParser.fold($0.title) == TaskParser.fold(title) && $0.due == due }) { return existing.id }
        let t = Todo(title: title, due: due, dateOnly: dateOnly, priority: priority, createdAt: Date(), source: source, leadHours: leadHours); data.tasks.append(t)
        do { try persist() } catch { data.tasks.removeAll { $0.id == t.id }; message = "Nie zapisano zadania: \(error.localizedDescription)"; return nil }
        await scheduleReminder(t)
        return t.id
    }
    func scheduleReminder(_ t: Todo) async {
        guard t.dateOnly != true, let due = t.due, due > Date(), !t.done else { return }
        do {
            let center = UNUserNotificationCenter.current()
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { message = "Zadanie zapisane, ale powiadomienia są wyłączone."; return }
            let content = UNMutableNotificationContent(); content.title = "JARA – przypomnienie"; content.body = t.title; content.sound = .default
            guard due > Date() else { return }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSinceNow), repeats: false)
            try await center.add(UNNotificationRequest(identifier: t.id.uuidString, content: content, trigger: trigger))
        } catch { message = "Zadanie zapisane. Błąd przypomnienia: \(error.localizedDescription)" }
    }
    func commitMeeting(result: MeetingResult, drafts: [MeetingDraft], conversation: Conversation) async throws {
        guard !busy, !recording, result.meeting_id == conversation.id, data.conversations.contains(where: { $0.id == conversation.id }) else { throw MeetingAnalysis.error("Nie można teraz zapisać spotkania.") }
        let before = data
        let plan = MeetingAnalysis.commitPlan(result: result, drafts: drafts, conversation: conversation, stored: before)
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
    func updateTask(_ edited: Todo) async -> Bool {
        guard let i = data.tasks.firstIndex(where: { $0.id == edited.id }) else { return false }
        let before = data.tasks[i]
        data.tasks[i] = edited
        do { try persist() } catch { data.tasks[i] = before; message = "Nie zapisano zmian: \(error.localizedDescription)"; return false }
        if before.title != edited.title || before.due != edited.due || before.dateOnly != edited.dateOnly || before.done != edited.done {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [edited.id.uuidString])
            await scheduleReminder(edited)
        }
        return true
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
        do { try persist() } catch { data.tasks = before; message = "Nie usunięto zadań: \(error.localizedDescription)"; return }
        let identifiers = plan.removed.map { $0.id.uuidString }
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
    var body: some Scene { WindowGroup { RootView().environmentObject(store).environmentObject(ai).preferredColorScheme(.dark) } }
}
struct RootView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        TabView(selection: $s.tab) {
            NavigationStack { RecordView().modifier(QuickAddModifier()) }.tabItem { Label("Słuchaj", systemImage: "mic.fill") }.tag(0)
            NavigationStack { LibraryView().modifier(QuickAddModifier()) }.tabItem { Label("Rozmowy", systemImage: "waveform") }.tag(1)
            NavigationStack { TasksView().modifier(QuickAddModifier()) }.tabItem { Label("Zadania", systemImage: "checklist") }.tag(2)
            NavigationStack { MeetingsView().modifier(QuickAddModifier()) }.tabItem { Label("Spotkania", systemImage: "person.2") }.tag(4)
            NavigationStack { SettingsView().modifier(QuickAddModifier()) }.tabItem { Label("Więcej", systemImage: "gearshape") }.tag(3)
        }.tint(.mint).sheet(isPresented: $s.review) { DraftReviewView() }.alert("JARA", isPresented: Binding(get: { !s.message.isEmpty }, set: { if !$0 { s.message = "" } })) { Button("OK") { s.message = "" } } message: { Text(s.message) }
    }
}
struct RecordView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Twoja osobista asystentka").foregroundStyle(.secondary)
                VStack(spacing: 20) {
                    Image(systemName: s.recording ? "waveform" : "mic.circle").font(.system(size: 66)).foregroundStyle(s.recording ? .red : .mint)
                    Text(s.recording ? (s.microphoneLive ? (s.voiceMode ? "Słucham polecenia" : "Nagrywanie trwa") : s.recordingStatus) : "Gotowa do słuchania").font(.title2.bold())
                    if s.recording && s.recordingGaps > 0 { Text("Przerwy mikrofonu: \(s.recordingGaps)").foregroundStyle(.orange) }
                    if let started = s.started { Text(started, style: .timer).font(.system(size: 42, weight: .semibold, design: .monospaced)) }
                    Button { if s.recording { Task { await s.stopAndAnalyze() } } else { Task { await s.start() } } } label: { Label(s.recording ? (s.voiceMode ? "Zakończ i analizuj" : "Zakończ i transkrybuj") : "Rozpocznij nagrywanie", systemImage: s.recording ? "stop.fill" : "mic.fill").frame(maxWidth: .infinity).padding(10) }.buttonStyle(.borderedProminent).tint(s.recording ? .red : .mint).disabled(s.busy)
                    if s.recording && !s.voiceMode { Button("Zakończ tylko z zapisem") { Task { await s.stop() } }.disabled(s.busy) }
                    if !s.recording { Button { Task { await s.start(voice: true) } } label: { Label("Polecenie głosowe", systemImage: "mic.badge.plus").frame(maxWidth: .infinity).padding(8) }.buttonStyle(.bordered).disabled(s.busy) }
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
    var body: some View {
        if let c = s.data.conversations.first(where: {$0.id == id}) {
            Form {
                Section("Dźwięk") {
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
                    Section("Analiza spotkania w ChatGPT") {
                        NavigationLink { MeetingImportView(id: id) } label: { Label("Przekaż tekst do analizy do ChatGPT", systemImage: "square.and.arrow.up") }.disabled(c.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || s.busy || s.recording || c.transcriptProgress?.finished == false)
                        if let m = s.data.meetings?.first(where: { $0.id == id }) { NavigationLink { MeetingDetailView(id: m.id) } label: { Label("Zapisane spotkanie", systemImage: "doc.text") } }
                    }
                }
                Section("Notatka / transkrypcja") {
                    TextEditor(text: Binding(get: { s.data.conversations.first(where: {$0.id == id})?.text ?? "" }, set: { s.updateText(id, $0) }))
                        .frame(minHeight: 160).disabled(s.processingID == id)
                }
            }.navigationTitle("Rozmowa")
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
            Section("Organizacja") { NavigationLink("Moje notatki") { NotesView() }; NavigationLink("Plan spotkań") { PlannedMeetingsView() } }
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
            Section("JARA Native 0.6.5") { Text("Nagrania i dane lokalne. Analiza ChatGPT jest opcjonalna. Polecenia głosowe nadal korzystają z lokalnych reguł. Nagrywaj za wiedzą rozmówców i przesyłaj tylko dane, do których masz uprawnienia.") }
        }.navigationTitle("Więcej")
    }
}
