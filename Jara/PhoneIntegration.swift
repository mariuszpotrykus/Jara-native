import SwiftUI
import LocalAuthentication
import EventKit
import EventKitUI
import AppIntents

@MainActor enum PhoneAccess {
    static func authenticate() async throws {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw error ?? LocalSpeech.failure("Ustaw kod blokady iPhone’a.")
        }
        guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Odblokuj prywatne dane JARY") else { throw LocalSpeech.failure("Nie odblokowano JARY.") }
    }
}
struct PhoneSecuritySettings: View {
    @AppStorage("JaraDeviceLock") private var enabled = false
    @State private var changing = false
    @State private var error = ""
    var body: some View {
        Form {
            Toggle("Blokada Face ID / kod urządzenia", isOn: Binding(get: { enabled }, set: { value in
                guard !changing else { return }; changing = true; error = ""
                Task { @MainActor in
                    defer { changing = false }
                    do { try await PhoneAccess.authenticate(); enabled = value }
                    catch { self.error = error.localizedDescription }
                }
            })).disabled(changing)
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Text("Po powrocie z tła JARA wymaga odblokowania. Nagrywanie nie jest zatrzymywane przez samą blokadę aplikacji. To blokada interfejsu, nie dodatkowe szyfrowanie plików ani kopii TAR.").font(.footnote)
        }.navigationTitle("Prywatność")
    }
}
struct ProtectedRoot: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.scenePhase) private var phase
    @AppStorage("JaraDeviceLock") private var enabled = false
    @AppStorage("JaraPendingRoute") private var pending = ""
    @State private var locked = UserDefaults.standard.bool(forKey: "JaraDeviceLock")
    @State private var authenticating = false
    @State private var error = ""
    @State private var sheet: QuickRoute?
    var body: some View {
        ZStack {
            if enabled && locked {
                VStack(spacing: 20) {
                    Image(systemName: "lock.shield").font(.system(size: 60)).foregroundStyle(.mint)
                    Text("JARA zablokowana").font(.title2.bold())
                    if s.recording { Label("Sesja nagrywania nadal otwarta", systemImage: "mic.fill").foregroundStyle(.orange) }
                    Button(authenticating ? "Odblokowywanie…" : "Odblokuj") { unlock() }.buttonStyle(.borderedProminent).disabled(authenticating)
                    if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.secondary) }
                }.padding()
            } else {
                RootView().id(s.restoreGeneration)
                    .sheet(item: $sheet) { route in
                        switch route {
                        case .note: NoteEditor(note: PersonalNote())
                        case .voice: QuickVoiceNoteView()
                        case .meeting: QuickRecordingSheet()
                        case .calendar: NavigationStack { TaskCalendarView() }
                        default: EmptyView()
                        }
                    }
            }
            if enabled && phase != .active { Color.black.ignoresSafeArea().overlay { Image(systemName: "lock.shield").font(.largeTitle).foregroundStyle(.mint) }.accessibilityHidden(true) }
        }
        .onAppear { handlePending() }
        .onChange(of: pending) { _,_ in handlePending() }
        .onChange(of: s.backupInProgress) { _,_ in handlePending() }
        .onChange(of: phase) { _, value in
            if value == .background && enabled { locked = true; sheet = nil; s.stopPlayback(); s.stopSpokenOutput() }
            if value == .active { handlePending() }
        }
        .onChange(of: enabled) { _, value in if !value { locked = false; handlePending() } }
        .onOpenURL { url in if let route = QuickRoute.parse(url) { pending = route.rawValue; handlePending() } }
    }
    private func unlock() {
        guard !authenticating else { return }; authenticating = true; error = ""
        Task { @MainActor in
            defer { authenticating = false }
            do { try await PhoneAccess.authenticate(); if phase != .background { locked = false; handlePending() } }
            catch { self.error = error.localizedDescription }
        }
    }
    private func handlePending() {
        guard phase == .active, !enabled || !locked, !s.backupInProgress, let route = QuickRoute(rawValue: pending) else { return }
        pending = ""
        switch route {
        case .today: sheet = nil; s.tab = 0
        case .tasks: sheet = nil; s.todayOnly = false; s.taskFilterReset += 1; s.tab = 2
        default: sheet = route
        }
    }
}
struct QuickRecordingSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { NavigationStack { RecordView().toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } } } }
}

struct OpenJaraNote: AppIntent {
    static var title: LocalizedStringResource = "Nowa notatka w JARZE"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { UserDefaults.standard.set("note", forKey: "JaraPendingRoute"); return .result() }
}
struct OpenJaraVoice: AppIntent {
    static var title: LocalizedStringResource = "Notatka głosowa w JARZE"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { UserDefaults.standard.set("voice", forKey: "JaraPendingRoute"); return .result() }
}
struct OpenJaraToday: AppIntent {
    static var title: LocalizedStringResource = "Pulpit dnia JARY"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { UserDefaults.standard.set("today", forKey: "JaraPendingRoute"); return .result() }
}
struct JaraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenJaraNote(), phrases: ["Nowa notatka w \(.applicationName)"], shortTitle: "Nowa notatka", systemImageName: "note.text")
        AppShortcut(intent: OpenJaraVoice(), phrases: ["Notatka głosowa w \(.applicationName)"], shortTitle: "Notatka głosowa", systemImageName: "mic")
        AppShortcut(intent: OpenJaraToday(), phrases: ["Otwórz dzień w \(.applicationName)"], shortTitle: "Pulpit dnia", systemImageName: "sun.max")
    }
}

struct AppleCalendarEditor: UIViewControllerRepresentable {
    let draft: CalendarDraft
    @Environment(\.dismiss) private var dismiss
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        controller.eventStore = context.coordinator.store
        let event = EKEvent(eventStore: context.coordinator.store)
        event.title = draft.title; event.startDate = draft.start; event.endDate = draft.end; event.isAllDay = draft.allDay
        controller.event = event; controller.editViewDelegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}
    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let store = EKEventStore()
        let parent: AppleCalendarEditor
        init(_ parent: AppleCalendarEditor) { self.parent = parent }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { parent.dismiss() }
    }
}
struct AppleCalendarView: View {
    @EnvironmentObject var s: JaraStore
    @State private var draft: CalendarDraft?
    var body: some View {
        List {
            Section { Text("Wybierz pozycję i potwierdź zapis w kalendarzu Apple. JARA nie odczytuje prywatnego kalendarza i nie synchronizuje późniejszych zmian. Ponowne dodanie może utworzyć duplikat.").font(.footnote) }
            Section("Zadania z terminem") {
                ForEach(CommandCenterLogic.sortedOpen(s.data.tasks, now: s.priorityClock).filter { $0.due != nil }) { task in
                    Button { draft = CalendarDraft.task(task) } label: { CommandTaskRow(task: task) }
                }
            }
            Section("Spotkania") {
                ForEach(CommandCenterLogic.upcoming(s.data.plannedMeetings ?? [], now: s.priorityClock)) { meeting in
                    Button { draft = .meeting(meeting) } label: { VStack(alignment: .leading) { Text(meeting.title); Text(meeting.date.formatted()).font(.caption) } }
                }
            }
        }.navigationTitle("Kalendarz Apple").sheet(item: $draft) { AppleCalendarEditor(draft: $0) }
    }
}

struct QuickVoiceNoteView: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    @State private var note = PersonalNote()
    @State private var ownsRecording = false
    @State private var working = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Głos") {
                    if ownsRecording && s.recording {
                        Text(s.microphoneLive ? "Nagrywanie notatki" : s.recordingStatus).foregroundStyle(.red)
                        Button("Zakończ i zamień na tekst") { working = true; Task { @MainActor in
                            defer { working = false; ownsRecording = false }
                            if let c = await s.stop() {
                                await s.transcribe(c, forNote: true)
                                if let saved = s.data.conversations.first(where: { $0.id == c.id }), saved.transcriptProgress?.finished == true { note.text = saved.text }
                            }
                        } }.disabled(s.busy || working)
                    } else {
                        Button("Nagraj krótką notatkę") { working = true; Task { @MainActor in
                            await s.start(); ownsRecording = s.recording; working = false
                        } }.disabled(s.recording || s.busy || working || s.storageBlocked)
                    }
                    if working || s.busy { AnalysisProgressView() }
                    if !s.message.isEmpty { Text(s.message).font(.caption).foregroundStyle(.orange) }
                    Text("Dźwięk pozostaje w Rozmowach. Jeśli transkrypcja nie powiedzie się, możesz ją wznowić i utworzyć notatkę z rozmowy.").font(.caption)
                }
                Section("Sprawdź i zapisz") {
                    TextField("Tytuł (opcjonalny)", text: $note.title)
                    TextEditor(text: $note.text).frame(minHeight: 120)
                    Picker("Zadanie", selection: $note.taskID) { Text("Brak").tag(UUID?.none); ForEach(s.data.tasks) { Text($0.title).tag(Optional($0.id)) } }
                    Picker("Spotkanie", selection: $note.meetingID) { Text("Brak").tag(UUID?.none); ForEach(s.data.plannedMeetings ?? []) { Text($0.title).tag(Optional($0.id)) } }
                }
            }.navigationTitle("Notatka głosowa").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() }.disabled(working || (ownsRecording && s.recording)) }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz") { if s.saveQuickNote(note) { dismiss() } }.disabled(working || s.busy || s.recording || (note.title + note.text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }.interactiveDismissDisabled(working || (ownsRecording && s.recording))
    }
}
