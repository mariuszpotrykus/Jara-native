import SwiftUI
import AVFoundation
import Speech
import UserNotifications

struct Conversation: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var file: String
    var text = ""
}
struct Todo: Codable, Identifiable {
    var id = UUID()
    var title: String
    var due: Date?
    var done = false
}
struct Stored: Codable {
    var conversations: [Conversation] = []
    var tasks: [Todo] = []
}
@MainActor final class JaraStore: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var data = Stored()
    @Published var recording = false
    @Published var playing: UUID?
    @Published var started: Date?
    @Published var message = ""
    @Published var busy = false
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var active: Conversation?
    private var speechTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var interruption: NSObjectProtocol?
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Jara", isDirectory: true)
    private var stateURL: URL { folder.appendingPathComponent("state.json") }
    override init() {
        super.init()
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
            if type == AVAudioSession.InterruptionType.began.rawValue {
                Task { @MainActor in
                    guard let self, self.recording else { return }
                    self.stop(); self.message = "Nagrywanie przerwane przez system. Zapisano dostępny fragment."
                }
            }
        }
    }
    func save() {
        do { try JSONEncoder().encode(data).write(to: stateURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        catch { message = "Nie udało się zapisać danych: \(error.localizedDescription)" }
    }
    func url(_ c: Conversation) -> URL { folder.appendingPathComponent(c.file) }
    func start() async {
        guard !recording, !busy else { return }
        busy = true; defer { busy = false }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { message = "Włącz mikrofon w Ustawieniach iPhone’a."; return }
        stopPlayback()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let c = Conversation(file: "\(UUID().uuidString).m4a")
            let r = try AVAudioRecorder(url: url(c), settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
            r.delegate = self
            guard r.prepareToRecord() else { throw NSError(domain: "Jara", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nie przygotowano nagrywania"]) }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url(c).path)
            guard r.record() else { throw NSError(domain: "Jara", code: 2, userInfo: [NSLocalizedDescriptionKey: "Nie rozpoczęto nagrywania"]) }
            recorder = r; active = c; started = Date(); recording = true; message = ""
        } catch { message = error.localizedDescription; try? AVAudioSession.sharedInstance().setActive(false) }
    }
    func stop() {
        guard recording else { return }
        recording = false; started = nil
        recorder?.stop(); recorder = nil
        if let c = active { data.conversations.insert(c, at: 0); save() }
        active = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            if self.recording, self.recorder === recorder { self.stop(); self.message = flag ? "Nagrywanie zakończone przez system." : "Nagrywanie zakończone błędem." }
        }
    }
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            if self.recorder === recorder { self.stop(); self.message = "Błąd zapisu dźwięku: \(error?.localizedDescription ?? "nieznany")" }
        }
    }
    func play(_ c: Conversation) {
        guard !recording else { return }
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
    func transcribe(_ c: Conversation) async {
        guard !recording, !busy else { return }
        busy = true
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) } }
        guard status == .authorized else { busy = false; message = "Brak zgody na rozpoznawanie mowy."; return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "pl-PL")), recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else { busy = false; message = "Lokalne rozpoznawanie polskiego przez Apple jest niedostępne. Nagranie pozostaje zapisane. Whisper dodamy osobno."; return }
        let request = SFSpeechURLRecognitionRequest(url: url(c)); request.requiresOnDeviceRecognition = true; request.shouldReportPartialResults = false
        speechRecognizer = recognizer
        speechTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result, result.isFinal { self.updateText(c.id, result.bestTranscription.formattedString); self.busy = false; self.speechTask = nil; self.speechRecognizer = nil }
                else if let error { self.busy = false; self.message = "Transkrypcja: \(error.localizedDescription)"; self.speechTask = nil; self.speechRecognizer = nil }
            }
        }
    }
    func addTask(_ title: String, due: Date?) async {
        let t = Todo(title: title, due: due); data.tasks.append(t); save()
        guard let due, due > Date() else { return }
        do {
            let center = UNUserNotificationCenter.current()
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { message = "Zadanie zapisane, ale powiadomienia są wyłączone."; return }
            let content = UNMutableNotificationContent(); content.title = "JARA – przypomnienie"; content.body = title; content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSinceNow), repeats: false)
            try await center.add(UNNotificationRequest(identifier: t.id.uuidString, content: content, trigger: trigger))
        } catch { message = "Zadanie zapisane. Błąd przypomnienia: \(error.localizedDescription)" }
    }
    func toggle(_ t: Todo) { guard let i = data.tasks.firstIndex(where: {$0.id == t.id}) else { return }; data.tasks[i].done.toggle(); if data.tasks[i].done { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [t.id.uuidString]) }; save() }
    func deleteTask(_ t: Todo) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [t.id.uuidString]); data.tasks.removeAll {$0.id == t.id}; save() }
}

@main struct JaraApp: App {
    @StateObject private var store = JaraStore()
    var body: some Scene { WindowGroup { RootView().environmentObject(store).preferredColorScheme(.dark) } }
}
struct RootView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        TabView {
            NavigationStack { RecordView() }.tabItem { Label("Słuchaj", systemImage: "mic.fill") }
            NavigationStack { LibraryView() }.tabItem { Label("Rozmowy", systemImage: "waveform") }
            NavigationStack { TasksView() }.tabItem { Label("Zadania", systemImage: "checklist") }
            NavigationStack { Form { Section("JARA Native 0.1") { Text("Dane lokalne. Brak płatnego API. Rozpoznawanie Apple tylko na urządzeniu, jeśli obsługiwane. Whisper i automatyczna analiza jeszcze niedostępne."); Text("Nagrywaj za wiedzą rozmówców. Przerwania systemowe mogą zakończyć sesję.") } }.navigationTitle("Informacje") }.tabItem { Label("Więcej", systemImage: "gearshape") }
        }.tint(.mint).alert("JARA", isPresented: Binding(get: { !s.message.isEmpty }, set: { if !$0 { s.message = "" } })) { Button("OK") { s.message = "" } } message: { Text(s.message) }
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
                    Text(s.recording ? "Nagrywanie trwa" : "Gotowa do słuchania").font(.title2.bold())
                    if let started = s.started { Text(started, style: .timer).font(.system(size: 42, weight: .semibold, design: .monospaced)) }
                    Button { if s.recording { s.stop() } else { Task { await s.start() } } } label: { Label(s.recording ? "Zakończ i zapisz" : "Rozpocznij nagrywanie", systemImage: s.recording ? "stop.fill" : "mic.fill").frame(maxWidth: .infinity).padding(10) }.buttonStyle(.borderedProminent).tint(s.recording ? .red : .mint).disabled(s.busy)
                    Text("Po rozpoczęciu możesz zablokować ekran. Nagranie jest zapisywane lokalnie.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: .infinity).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24))
                HStack { stat("Rozmowy", s.data.conversations.count); stat("Otwarte zadania", s.data.tasks.filter{ !$0.done }.count) }
                Text("Nagrywanie tylko po Twoim poleceniu i za wiedzą rozmówców.").font(.footnote).foregroundStyle(.secondary)
            }.padding()
        }.navigationTitle("JARA AI")
    }
    func stat(_ label: String, _ count: Int) -> some View { VStack(alignment: .leading) { Text("\(count)").font(.largeTitle.bold()); Text(label).font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading).padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16)) }
}
struct LibraryView: View {
    @EnvironmentObject var s: JaraStore
    var body: some View {
        List { if s.data.conversations.isEmpty { Text("Nie masz jeszcze nagrań.").foregroundStyle(.secondary) }; ForEach(s.data.conversations) { c in NavigationLink { ConversationView(id: c.id) } label: { VStack(alignment: .leading) { Text(c.date.formatted(date: .abbreviated, time: .shortened)); Text(c.text.isEmpty ? "Nagranie lokalne" : c.text).lineLimit(2).font(.caption).foregroundStyle(.secondary) } } } }.navigationTitle("Rozmowy")
    }
}
struct ConversationView: View {
    @EnvironmentObject var s: JaraStore
    let id: UUID
    var body: some View {
        if let c = s.data.conversations.first(where: {$0.id == id}) {
            Form {
                Section("Dźwięk") { Button(s.playing == id ? "Zatrzymaj odsłuch" : "Odsłuchaj") { s.play(c) }.disabled(s.recording); ShareLink(item: s.url(c)) { Label("Eksportuj nagranie", systemImage: "square.and.arrow.up") }; Button("Próba lokalnej transkrypcji (Apple)") { Task { await s.transcribe(c) } }.disabled(s.busy || s.recording); if s.busy { ProgressView() } }
                Section("Notatka / transkrypcja") { TextEditor(text: Binding(get: { s.data.conversations.first(where: {$0.id == id})?.text ?? "" }, set: {s.updateText(id, $0)})).frame(minHeight: 160) }
            }.navigationTitle("Rozmowa")
        } else { Text("Brak rozmowy") }
    }
}
struct TasksView: View {
    @EnvironmentObject var s: JaraStore
    @State private var adding = false
    @State private var title = ""
    @State private var timed = false
    @State private var due = Date().addingTimeInterval(3600)
    var body: some View {
        List { if s.data.tasks.isEmpty { Text("Brak zadań. Dodaj pierwsze przyciskiem +.") }; ForEach(s.data.tasks) { t in HStack { Button { s.toggle(t) } label: { Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2) }.buttonStyle(.borderless); VStack(alignment: .leading) { Text(t.title).strikethrough(t.done); if let due = t.due { Text(due.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary) } } }.swipeActions { Button(role: .destructive) { s.deleteTask(t) } label: { Label("Usuń", systemImage: "trash") } } } }.navigationTitle("Zadania").toolbar { Button { title = ""; timed = false; due = Date().addingTimeInterval(3600); adding = true } label: { Image(systemName: "plus") } }.sheet(isPresented: $adding) { NavigationStack { Form { TextField("Co masz zrobić?", text: $title); Toggle("Przypomnienie", isOn: $timed); if timed { DatePicker("Termin", selection: $due, in: Date()...) } }.navigationTitle("Nowe zadanie").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { adding = false } }; ToolbarItem(placement: .confirmationAction) { Button("Zapisz") { let name = title.trimmingCharacters(in: .whitespacesAndNewlines); let date = timed ? due : nil; adding = false; Task { await s.addTask(name, due: date) } }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } } } }
    }
}
