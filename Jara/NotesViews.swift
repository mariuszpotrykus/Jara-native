import SwiftUI

struct NotesView: View {
    @EnvironmentObject var s: JaraStore
    var taskID: UUID? = nil
    var meetingID: UUID? = nil
    @State private var query = ""
    @State private var filter = "Wszystkie"
    @State private var archived = false
    @State private var oldest = false
    @State private var editor: PersonalNote?
    var body: some View {
        List {
            if taskID == nil && meetingID == nil {
                Picker("Rodzaj", selection: $filter) { ForEach(["Wszystkie", "Zadania", "Spotkania", "Samodzielne"], id: \.self) { Text($0) } }
                Toggle("Archiwum", isOn: $archived)
                Toggle("Od najstarszych", isOn: $oldest)
            }
            ForEach(visible) { note in
                Button { editor = note } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(note.title.isEmpty ? "Notatka" : note.title).font(.headline); if note.pinned { Image(systemName: "pin.fill").foregroundStyle(.mint) } }
                        Text(note.text).lineLimit(4)
                        Text(note.updated.formatted()).font(.caption).foregroundStyle(.secondary)
                        if let id = note.taskID { Text(s.data.tasks.first { $0.id == id }?.title ?? "Usunięte zadanie").font(.caption).foregroundStyle(.mint) }
                        if let id = note.meetingID { Text(s.data.plannedMeetings?.first { $0.id == id }?.title ?? "Usunięte spotkanie").font(.caption).foregroundStyle(.mint) }
                    }.foregroundStyle(Color.primary)
                }
                if meetingID != nil { Button { var n = note; n.discussed.toggle(); s.putNote(n) } label: { Label(note.discussed ? "Omówiono" : "Do omówienia", systemImage: note.discussed ? "checkmark.circle.fill" : "circle") }.buttonStyle(.borderless) }
            }
        }.navigationTitle(taskID != nil ? "Historia zadania" : meetingID != nil ? "Tematy spotkania" : "Moje notatki")
        .searchable(text: $query).toolbar { ToolbarItem(placement: .primaryAction) { Button { editor = PersonalNote(taskID: taskID, meetingID: meetingID) } label: { Image(systemName: "plus") } } }
        .sheet(item: $editor) { NoteEditor(note: $0) }
    }
    private var visible: [PersonalNote] {
        (s.data.personalNotes ?? []).filter { n in
            n.archived == archived && (taskID == nil || n.taskID == taskID) && (meetingID == nil || n.meetingID == meetingID) && (filter == "Wszystkie" || (filter == "Zadania" && n.taskID != nil) || (filter == "Spotkania" && n.meetingID != nil) || (filter == "Samodzielne" && n.taskID == nil && n.meetingID == nil)) && (query.isEmpty || (n.title + " " + n.text).localizedCaseInsensitiveContains(query))
        }.sorted { a,b in a.pinned != b.pinned ? a.pinned : (oldest ? a.updated < b.updated : a.updated > b.updated) }
    }
}

extension JaraStore {
    func putNote(_ note: PersonalNote) {
        var notes = data.personalNotes ?? []
        var n = note; n.updated = Date()
        if let i = notes.firstIndex(where: { $0.id == n.id }) { notes[i] = n } else { notes.append(n) }
        data.personalNotes = notes; save()
    }
}
struct NoteEditor: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    @State var note: PersonalNote
    @State private var deleting = false
    @State private var converting = false
    var body: some View {
        NavigationStack {
            Form {
                TextField("Tytuł", text: $note.title)
                TextEditor(text: $note.text).frame(minHeight: 150)
                Text("Możesz użyć mikrofonu dyktowania na klawiaturze.").font(.caption)
                Picker("Zadanie", selection: $note.taskID) {
                    Text("Brak").tag(nil as UUID?)
                    ForEach(s.data.tasks) { Text($0.title).tag(Optional($0.id)) }
                }
                Picker("Spotkanie", selection: $note.meetingID) {
                    Text("Brak").tag(nil as UUID?)
                    ForEach(s.data.plannedMeetings ?? []) { Text($0.title).tag(Optional($0.id)) }
                }
                Picker("Projekt", selection: $note.projectID) {
                    Text("Bez projektu").tag(nil as UUID?)
                    ForEach((s.data.projects ?? []).filter { !$0.archived || $0.id == note.projectID }) { Text($0.title).tag(Optional($0.id)) }
                }
                Toggle("Przypnij", isOn: $note.pinned)
                Toggle("Archiwizuj", isOn: $note.archived)
                Button("Utwórz zadanie z notatki") { converting = true; Task { @MainActor in
                    defer { converting = false }
                    if let id = await s.addTask(note.title.isEmpty ? note.text : note.title, due: nil, projectID: note.projectID) { note.taskID = id; s.putNote(note); dismiss() }
                } }.disabled(converting || note.taskID != nil || empty)
                Button("Usuń notatkę", role: .destructive) { deleting = true }
            }.navigationTitle("Notatka").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz") { s.putNote(note); dismiss() }.disabled(empty || converting) }
            }.confirmationDialog("Usunąć notatkę?", isPresented: $deleting) { Button("Usuń", role: .destructive) { s.data.personalNotes?.removeAll { $0.id == note.id }; s.save(); dismiss() } }
        }.interactiveDismissDisabled(converting)
    }
    private var empty: Bool { (note.title + note.text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
struct PlannedMeetingsView: View {
    @EnvironmentObject var s: JaraStore
    @State private var editor: PlannedMeeting?
    var body: some View {
        List {
            ForEach((s.data.plannedMeetings ?? []).sorted { $0.date < $1.date }) { m in
                NavigationLink { NotesView(meetingID: m.id) } label: { VStack(alignment: .leading) { Text(m.title); Text(m.date.formatted()).font(.caption) } }
                    .swipeActions { Button("Edytuj") { editor = m }.tint(.mint) }
            }
        }.navigationTitle("Plan spotkań").toolbar { Button { editor = PlannedMeeting() } label: { Image(systemName: "plus") } }
        .sheet(item: $editor) { PlannedMeetingEditor(meeting: $0) }
    }
}
struct PlannedMeetingEditor: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    @State var meeting: PlannedMeeting
    var body: some View {
        NavigationStack { Form { TextField("Nazwa spotkania", text: $meeting.title); DatePicker("Termin", selection: $meeting.date)
            Picker("Projekt", selection: $meeting.projectID) {
                Text("Bez projektu").tag(nil as UUID?)
                ForEach((s.data.projects ?? []).filter { !$0.archived || $0.id == meeting.projectID }) { Text($0.title).tag(Optional($0.id)) }
            }
        }.navigationTitle("Plan spotkania").toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Zapisz") { var items = s.data.plannedMeetings ?? []; items.removeAll { $0.id == meeting.id }; items.append(meeting); s.data.plannedMeetings = items; s.save(); dismiss() }.disabled(meeting.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        } }
    }
}
struct QuickAddModifier: ViewModifier {
    @State private var menu = false
    @State private var voice = false
    @State private var note: PersonalNote?
    @State private var task = false
    @State private var meeting: PlannedMeeting?
    func body(content: Content) -> some View {
        content.toolbar { ToolbarItem(placement: .topBarTrailing) { Button { menu = true } label: { Image(systemName: "plus.circle") } } }
            .confirmationDialog("Dodaj", isPresented: $menu) { Button("Notatka / aktualizacja zadania") { note = PersonalNote() }; Button("Notatka głosowa") { voice = true }; Button("Zadanie") { task = true }; Button("Plan spotkania") { meeting = PlannedMeeting() } }
            .sheet(item: $note) { NoteEditor(note: $0) }.sheet(isPresented: $voice) { QuickVoiceNoteView() }.sheet(isPresented: $task) { TaskEditorView(task: nil) }.sheet(item: $meeting) { PlannedMeetingEditor(meeting: $0) }
    }
}
