import SwiftUI
import AVFoundation
import Speech
import UserNotifications

struct Conversation: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var file: String
    var text = ""
    var isCommand: Bool? = nil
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
    func start(voice: Bool = false) async {
        guard !recording, !busy else { return }
        busy = true; defer { busy = false }
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { message = "Włącz mikrofon w Ustawieniach iPhone’a."; return }
        stopPlayback()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let c = Conversation(file: "\(UUID().uuidString).m4a", isCommand: voice)
            let r = try AVAudioRecorder(url: url(c), settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
            r.delegate = self
            guard r.prepareToRecord() else { throw NSError(domain: "Jara", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nie przygotowano nagrywania"]) }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url(c).path)
            guard r.record() else { throw NSError(domain: "Jara", code: 2, userInfo: [NSLocalizedDescriptionKey: "Nie rozpoczęto nagrywania"]) }
            recorder = r; active = c; started = Date(); recording = true; voiceMode = voice; message = ""
        } catch { message = error.localizedDescription; try? AVAudioSession.sharedInstance().setActive(false) }
    }
    @discardableResult func stop() -> Conversation? {
        guard recording else { return nil }
        let captured = active
        voiceMode = false
        recording = false; started = nil
        recorder?.stop(); recorder = nil
        if let c = active { data.conversations.insert(c, at: 0); save() }
        active = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return captured
    }
    func stopAndAnalyze() async { if let c = stop() { await transcribe(c) } }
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
                if let result, result.isFinal { let text = result.bestTranscription.formattedString; self.updateText(c.id, text); self.busy = false; self.speechTask = nil; self.speechRecognizer = nil; self.analyze(text, voice: c.isCommand == true, base: c.date) }
                else if let error { self.busy = false; self.message = "Transkrypcja: \(error.localizedDescription)"; self.speechTask = nil; self.speechRecognizer = nil }
            }
        }
    }
    func analyze(_ text: String, voice: Bool = false, base: Date = Date()) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { message = "Brak tekstu do analizy."; return }
        if voice {
            switch TaskParser.intent(text) {
            case .tasks: todayOnly = false; tab = 2; return
            case .today: todayOnly = true; tab = 2; return
            case .conversations: tab = 1; return
            case .add: break
            }
        }
        drafts = TaskParser.drafts(text, voice: voice, base: base).filter { d in
            !data.tasks.contains { t in TaskParser.fold(t.title) == TaskParser.fold(d.title) && t.due == d.due }
        }
        if drafts.isEmpty { message = "Nie znaleziono nowych zadań. Możesz poprawić transkrypcję i ponowić analizę." } else { review = true }
    }
    func saveDrafts() async {
        let chosen = drafts.filter { $0.selected && !TaskParser.clean($0.title).isEmpty }
        review = false; drafts = []
        for d in chosen { await addTask(TaskParser.clean(d.title), due: d.due, dateOnly: d.dateOnly) }
        todayOnly = false; tab = 2
    }
    func addTask(_ title: String, due: Date?, dateOnly: Bool = false) async {
        guard !data.tasks.contains(where: { TaskParser.fold($0.title) == TaskParser.fold(title) && $0.due == due }) else { return }
        let t = Todo(title: title, due: due, dateOnly: dateOnly); data.tasks.append(t); save()
        guard !dateOnly, let due, due > Date() else { return }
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
        TabView(selection: $s.tab) {
            NavigationStack { RecordView() }.tabItem { Label("Słuchaj", systemImage: "mic.fill") }.tag(0)
            NavigationStack { LibraryView() }.tabItem { Label("Rozmowy", systemImage: "waveform") }.tag(1)
            NavigationStack { TasksView() }.tabItem { Label("Zadania", systemImage: "checklist") }.tag(2)
            NavigationStack { Form { Section("JARA Native 0.2") { Text("Dane lokalne. Brak płatnego API. Rozpoznawanie Apple tylko na urządzeniu, jeśli obsługiwane. Zadania wykrywane lokalnie przez reguły językowe; sprawdź sugestie. Whisper i pełny model AI jeszcze niedostępne."); Text("Nagrywaj za wiedzą rozmówców. Przerwania systemowe mogą zakończyć sesję.") } }.navigationTitle("Informacje") }.tabItem { Label("Więcej", systemImage: "gearshape") }.tag(3)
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
                    Text(s.recording ? (s.voiceMode ? "Słucham polecenia" : "Nagrywanie trwa") : "Gotowa do słuchania").font(.title2.bold())
                    if let started = s.started { Text(started, style: .timer).font(.system(size: 42, weight: .semibold, design: .monospaced)) }
                    Button { if s.recording { Task { await s.stopAndAnalyze() } } else { Task { await s.start() } } } label: { Label(s.recording ? "Zakończ i analizuj" : "Rozpocznij nagrywanie", systemImage: s.recording ? "stop.fill" : "mic.fill").frame(maxWidth: .infinity).padding(10) }.buttonStyle(.borderedProminent).tint(s.recording ? .red : .mint).disabled(s.busy)
                    if s.recording && !s.voiceMode { Button("Zakończ tylko z zapisem") { s.stop() }.disabled(s.busy) }
                    if !s.recording { Button { Task { await s.start(voice: true) } } label: { Label("Polecenie głosowe", systemImage: "mic.badge.plus").frame(maxWidth: .infinity).padding(8) }.buttonStyle(.bordered).disabled(s.busy) }
                    if s.busy { ProgressView("Przetwarzanie lokalne…") }
                    Text("Po rozpoczęciu możesz zablokować ekran. Nagranie jest zapisywane lokalnie.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: .infinity).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24))
                Text("Powiedz np. Jara, dodaj zadanie: zadzwonić jutro o 10 do dostawcy. Możesz też powiedzieć: Pokaż zadania.").font(.footnote).foregroundStyle(.secondary)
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
        List { if s.data.conversations.isEmpty { Text("Nie masz jeszcze nagrań.").foregroundStyle(.secondary) }; ForEach(s.data.conversations) { c in NavigationLink { ConversationView(id: c.id) } label: { VStack(alignment: .leading) { Text(c.date.formatted(date: .abbreviated, time: .shortened)); Text(c.text.isEmpty ? (c.isCommand == true ? "Polecenie głosowe" : "Nagranie lokalne") : c.text).lineLimit(2).font(.caption).foregroundStyle(.secondary) } } } }.navigationTitle("Rozmowy")
    }
}
struct ConversationView: View {
    @EnvironmentObject var s: JaraStore
    let id: UUID
    var body: some View {
        if let c = s.data.conversations.first(where: {$0.id == id}) {
            Form {
                Section("Dźwięk") { Button(s.playing == id ? "Zatrzymaj odsłuch" : "Odsłuchaj") { s.play(c) }.disabled(s.recording); ShareLink(item: s.url(c)) { Label("Eksportuj nagranie", systemImage: "square.and.arrow.up") }; Button("Próba lokalnej transkrypcji (Apple)") { Task { await s.transcribe(c) } }.disabled(s.busy || s.recording); if s.busy { ProgressView() } }
                Section("Zadania z rozmowy") { Button("Wykryj zadania") { s.analyze(c.text, base: c.date) }.disabled(c.text.isEmpty || s.busy || s.recording) }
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
        List { if s.data.tasks.isEmpty { Text("Brak zadań. Dodaj pierwsze przyciskiem +.") }; if s.todayOnly { Text("Tylko otwarte zadania na dziś").font(.caption).foregroundStyle(.secondary) }; ForEach(s.data.tasks.filter { t in !s.todayOnly || (!t.done && (t.due.map { Calendar.current.isDateInToday($0) } ?? false)) }) { t in HStack { Button { s.toggle(t) } label: { Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2) }.buttonStyle(.borderless); VStack(alignment: .leading) { Text(t.title).strikethrough(t.done); if let due = t.due { Text(due.formatted(date: .abbreviated, time: t.dateOnly == true ? .omitted : .shortened)).font(.caption).foregroundStyle(.secondary) } } }.swipeActions { Button(role: .destructive) { s.deleteTask(t) } label: { Label("Usuń", systemImage: "trash") } } } }.navigationTitle("Zadania").toolbar { Button { s.todayOnly.toggle() } label: { Image(systemName: s.todayOnly ? "calendar.circle.fill" : "calendar.circle") }.accessibilityLabel(s.todayOnly ? "Pokaż wszystkie" : "Pokaż dzisiejsze"); Button { s.tab = 0; Task { await s.start(voice: true) } } label: { Image(systemName: "mic.fill") }.disabled(s.busy || s.recording); Button { title = ""; timed = false; due = Date().addingTimeInterval(3600); adding = true } label: { Image(systemName: "plus") } }.sheet(isPresented: $adding) { NavigationStack { Form { TextField("Co masz zrobić?", text: $title); Toggle("Przypomnienie", isOn: $timed); if timed { DatePicker("Termin", selection: $due, in: Date()...) } }.navigationTitle("Nowe zadanie").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { adding = false } }; ToolbarItem(placement: .confirmationAction) { Button("Zapisz") { let name = title.trimmingCharacters(in: .whitespacesAndNewlines); let date = timed ? due : nil; adding = false; Task { await s.addTask(name, due: date) } }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } } } }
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
