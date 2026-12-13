import SwiftUI

struct SpeakerReviewView: View {
    @EnvironmentObject var s: JaraStore
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var source: Conversation?
    @State private var slices: [SpeechSlice] = []
    @State private var newName = ""
    @State private var error = ""
    @State private var splitSlice: SpeechSlice?
    @State private var onlyUnknown = false
    @State private var dirty = false
    @State private var grouping = false
    @State private var groupFilter: Int? = nil
    @State private var pendingName = ""
    @State private var groupConfirm = false
    @State private var discardConfirm = false
    var body: some View {
        Form {
            if let c = source {
                let names = IntelligentMeetingLogic.names(c)
                let groups = Array(Set(slices.compactMap(\.suggestedGroup))).sorted()
                if !error.isEmpty { Section { Text(error).foregroundStyle(.red) } }
                Section("Powiązanie ze spotkaniem") {
                    Picker("Plan spotkania", selection: Binding<UUID?>(get: { source?.plannedMeetingID }, set: { source?.plannedMeetingID = $0; dirty = true })) {
                        Text("Bez planu").tag(nil as UUID?)
                        ForEach((s.data.plannedMeetings ?? []).sorted { $0.date > $1.date }) { m in Text(m.title + " · " + m.date.formatted(date: .abbreviated, time: .omitted)).tag(Optional(m.id)) }
                    }
                    let notes = IntelligentMeetingLogic.agenda(s.data.personalNotes ?? [], plannedID: c.plannedMeetingID)
                    ForEach(notes) { n in Label(n.title.isEmpty ? n.text : n.title, systemImage: n.discussed ? "checkmark.circle.fill" : "circle") }
                }
                Section("Uczestnicy") {
                    ForEach(names, id: \.self) { name in Label(name, systemImage: "person.circle") }
                    HStack {
                        TextField("Imię / nazwa", text: $newName)
                        Button("Dodaj") {
                            if let name = CommandCenterLogic.cleanOwner(newName), !names.contains(where: { TaskParser.fold($0) == TaskParser.fold(name) }) { source?.participantNames = (source?.participantNames ?? []) + [name]; newName = ""; dirty = true }
                        }.disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                Section("Dialog – przypisz głosy") {
                    Text("Odsłuchaj fragment i wybierz rozmówcę. Apple zapisuje krótsze fragmenty ze znacznikami czasu; starsze transkrypcje i Whisper mają fragmenty do 25 sekund. Jeśli mówi kilka osób, podziel fragment. To ręczna weryfikacja, a nie automatyczna identyfikacja głosu.").font(.caption).foregroundStyle(.secondary)
                    Text("Przypisano \(slices.filter { $0.speaker != nil }.count) z \(slices.count) fragmentów").font(.caption)
                    Button(grouping ? "Analizuję próbki…" : "Zasugeruj grupy podobnych głosów (testowo)") {
                        grouping = true; error = ""
                        Task { @MainActor in
                            defer { grouping = false }
                            do { slices = try await s.suggestSpeakerGroups(c, slices: slices); groupFilter = nil; dirty = true }
                            catch { self.error = error.localizedDescription }
                        }
                    }.disabled(grouping || s.busy || s.recording || slices.isEmpty)
                    Text("Grupy są tylko sugestią na podstawie podobieństwa akustycznego, nie rozpoznaniem osoby. Mogą mieszać rozmówców lub rozdzielać jedną osobę. Nie są wysyłane do AI, dopóki sam nie przypiszesz imion.").font(.caption)
                    if !groups.isEmpty {
                        Picker("Grupa", selection: $groupFilter) {
                            Text("Wszystkie").tag(nil as Int?)
                            ForEach(groups, id: \.self) { Text("Grupa \($0)").tag(Optional($0)) }
                        }
                    }
                    if let group = groupFilter, slices.contains(where: { $0.suggestedGroup == group && $0.speaker == nil }) {
                        Menu("Przypisz nieoznaczone fragmenty grupy") {
                            ForEach(names, id: \.self) { name in Button(name) { pendingName = name; groupConfirm = true } }
                        }
                    }
                    Toggle("Tylko bez przypisania", isOn: $onlyUnknown)
                    if slices.isEmpty { Text("Najpierw wykonaj transkrypcję nagrania. Starszy tekst bez znaczników wymaga ponownej transkrypcji.") }
                    ForEach($slices) { $slice in
                        if (!onlyUnknown || slice.speaker == nil) && (groupFilter == nil || slice.suggestedGroup == groupFilter) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(IntelligentMeetingLogic.stamp(slice.start) + "–" + IntelligentMeetingLogic.stamp(slice.end)).font(.caption.monospacedDigit())
                                    Spacer()
                                    Button { s.playSample(c, slice: slice) } label: { Image(systemName: "play.circle.fill").font(.title2) }.buttonStyle(.borderless)
                                    Button { s.stopPlayback() } label: { Image(systemName: "stop.circle").font(.title2) }.buttonStyle(.borderless)
                                }
                                if let group = slice.suggestedGroup { Label("Sugerowana grupa \(group)", systemImage: "waveform").font(.caption).foregroundStyle(.secondary) }
                                TextField("Wypowiedź", text: $slice.text, axis: .vertical).onChange(of: slice.text) { _, _ in dirty = true }
                                Picker("Rozmówca", selection: Binding<String?>(get: { slice.speaker }, set: { slice.speaker = $0; dirty = true })) {
                                    Text("Nieustalony").tag(nil as String?)
                                    ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                                }
                                Button("Podziel fragment") { splitSlice = slice }.buttonStyle(.borderless).disabled(slice.end - slice.start < 0.4)
                            }
                        }
                    }
                }
                Section {
                    Button("Zapisz uczestników i agendę") {
                        save()
                    }.disabled(s.busy || s.recording)
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }
            } else { Text("Brak nagrania") }
        }.disabled(grouping).navigationTitle("Inteligentne spotkanie").navigationBarTitleDisplayMode(.inline)
        .onAppear { if source == nil, let c = s.data.conversations.first(where: { $0.id == id }) { source = c; slices = IntelligentMeetingLogic.slices(c) } }
        .onDisappear { s.stopPlayback() }
        .navigationBarBackButtonHidden(dirty || grouping)
        .toolbar {
            if dirty && !grouping { ToolbarItem(placement: .topBarLeading) { Button("Anuluj") { discardConfirm = true } } }
            ToolbarItem(placement: .topBarTrailing) { Button("Zapisz") { save() }.disabled(grouping || s.busy || s.recording || source == nil) }
        }
        .confirmationDialog("Przypisać grupę do: \(pendingName)?", isPresented: $groupConfirm, titleVisibility: .visible) {
            Button("Potwierdzam po odsłuchu") {
                if let group = groupFilter { for i in slices.indices where slices[i].suggestedGroup == group && slices[i].speaker == nil { slices[i].speaker = pendingName }; dirty = true }
            }
            Button("Anuluj", role: .cancel) {}
        } message: { Text("Grupa może zawierać kilka osób. Przypisanie obejmie wyłącznie nieoznaczone fragmenty i można je poprawić pojedynczo.") }
        .confirmationDialog("Odrzucić niezapisane zmiany?", isPresented: $discardConfirm) { Button("Odrzuć", role: .destructive) { dismiss() }; Button("Wróć", role: .cancel) {} }
        .interactiveDismissDisabled(grouping || dirty)
        .sheet(item: $splitSlice) { slice in
            SplitSpeechView(slice: slice) { parts in
                if let i = slices.firstIndex(where: { $0.id == slice.id }) { slices.replaceSubrange(i...i, with: parts); groupFilter = nil; dirty = true }
            }
        }
    }
    private func save() {
        guard var edited = source else { return }
        edited.speakerSlices = slices
        do { try s.saveMeetingSource(edited); dirty = false; dismiss() } catch { self.error = error.localizedDescription }
    }
}
struct SplitSpeechView: View {
    @Environment(\.dismiss) private var dismiss
    let slice: SpeechSlice
    let onSave: ([SpeechSlice]) -> Void
    @State private var fraction = 0.5
    @State private var first = ""
    @State private var second = ""
    var body: some View {
        let time = slice.start + fraction * (slice.end - slice.start)
        NavigationStack {
            Form {
                Section("Punkt zmiany rozmówcy") {
                    Text(IntelligentMeetingLogic.stamp(time)).monospacedDigit()
                    Slider(value: $fraction, in: 0.05...0.95)
                    Text("Ustaw przybliżony czas i popraw podział tekstu po odsłuchu.").font(.caption)
                }
                Section("Pierwsza wypowiedź") { TextEditor(text: $first).frame(minHeight: 80) }
                Section("Druga wypowiedź") { TextEditor(text: $second).frame(minHeight: 80) }
            }.navigationTitle("Podziel wypowiedź").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Podziel") { if let parts = IntelligentMeetingLogic.split(slice, at: time, first: first, second: second) { onSave(parts); dismiss() } }.disabled(IntelligentMeetingLogic.split(slice, at: time, first: first, second: second) == nil) }
            }
        }.onAppear {
            let words = slice.text.split(separator: " ")
            first = words.prefix(words.count / 2).joined(separator: " ")
            second = words.dropFirst(words.count / 2).joined(separator: " ")
        }
    }
}
