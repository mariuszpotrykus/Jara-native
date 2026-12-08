import SwiftUI
import PhotosUI
import UIKit
import Vision
import ImageIO

private enum PhotoOCR {
    static func jpeg(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 2600] as CFDictionary),
              let bytes = UIImage(cgImage: cg).jpegData(compressionQuality: 0.88) else { throw MeetingAnalysis.error("Nie udało się odczytać zdjęcia.") }
        return bytes
    }
    static func text(_ images: [Data]) throws -> String {
        var pages: [String] = []
        for (i, bytes) in images.enumerated() {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let supported = try request.supportedRecognitionLanguages()
            let languages = ["pl-PL", "en-US"].filter { supported.contains($0) }
            if !languages.isEmpty { request.recognitionLanguages = languages }
            request.automaticallyDetectsLanguage = !supported.contains("pl-PL")
            try VNImageRequestHandler(data: bytes, options: [:]).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            pages.append((images.count > 1 ? "[Zdjęcie \(i+1)]\n" : "") + lines.joined(separator: "\n"))
        }
        return pages.joined(separator: "\n\n")
    }
}

private struct JaraCamera: UIViewControllerRepresentable {
    var receive: (Data) -> Void
    var close: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController(); picker.sourceType = .camera; picker.delegate = context.coordinator; return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: JaraCamera
        init(_ parent: JaraCamera) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.close() }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let bytes = image.jpegData(compressionQuality: 0.95) { parent.receive(bytes) }
            parent.close()
        }
    }
}

struct PhotoTaskView: View {
    @EnvironmentObject var s: JaraStore
    @EnvironmentObject var ai: ChatGPTConnection
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var id = UUID()
    @State private var date = Date()
    @State private var photos: [Data] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var text = ""
    @State private var drafts: [MeetingDraft] = []
    @State private var resultText = ""
    @State private var detail = ""
    @State private var error = ""
    @State private var working = false
    @State private var saving = false
    @State private var analyzed = false
    @State private var includeTasks = false
    private var canSave: Bool { drafts.contains { $0.selected && $0.existingID == nil && TaskParser.clean($0.title).split(whereSeparator: { $0.isWhitespace }).count >= 2 } }
    var body: some View {
        NavigationStack {
            Form {
                Section("1. Źródło zadania") {
                    Button { camera = true } label: { Label("Zrób zdjęcie", systemImage: "camera") }.disabled(!UIImagePickerController.isSourceTypeAvailable(.camera) || photos.count >= 8)
                    PhotosPicker(selection: $picked, maxSelectionCount: max(1, 8 - photos.count), matching: .images) { Label("Wybierz zdjęcia lub zrzuty ekranu", systemImage: "photo.on.rectangle") }.disabled(photos.count >= 8)
                    if !photos.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(photos.indices, id: \.self) { i in
                                    VStack {
                                        if let image = UIImage(data: photos[i]) { Image(uiImage: image).resizable().scaledToFit().frame(width: 100, height: 100) }
                                        Button(role: .destructive) { photos.remove(at: i); text = ""; invalidate() } label: { Label("Usuń", systemImage: "trash").font(.caption) }.buttonStyle(.borderless)
                                    }
                                }
                            }
                        }
                        Text("Maks. 8 zdjęć. Wczytanie lub usunięcie zdjęcia zastępuje odczytany tekst.").font(.caption).foregroundStyle(.secondary)
                        Button("Odczytaj tekst ponownie") { Task { await recognize() } }
                    }
                    if working { ProgressView("Odczytuję tekst…") }
                    DatePicker("Data wiadomości", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    Text("Ustaw rzeczywistą datę maila, jeśli występuje w nim np. „jutro”. Domyślnie jest to teraz. Sprawdź adresata przed zatwierdzeniem.").font(.caption).foregroundStyle(.secondary)
                }.disabled(working || saving || ai.busy)
                Section("2. Tekst źródłowy") {
                    TextEditor(text: Binding(get: { text }, set: { text = $0; invalidate() })).frame(minHeight: 125)
                    Button("Wklej tekst ze schowka") { text = UIPasteboard.general.string ?? ""; invalidate(); analyzeLocal() }
                    Button { analyzeLocal() } label: { Label("Wygeneruj zadania lokalnie", systemImage: "checklist") }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text("Proste polecenia zostaną wykryte automatycznie. Lokalna analiza nie rozumie całej korespondencji; złożone wiadomości przekaż do ChatGPT.").font(.caption).foregroundStyle(.secondary)
                }.disabled(working || saving || ai.busy)
                Section("3. Dokładna analiza ChatGPT (opcjonalnie)") {
                    Toggle("Dołącz istniejące zadania", isOn: $includeTasks)
                    let export = PhotoTaskLogic.export(id: id, date: date, text: text, tasks: s.data.tasks, includeTasks: includeTasks)
                    DirectAIButton(prompt: text.isEmpty ? "" : export, onResult: { raw in resultText = raw; importResult() }, onError: { error = $0 })
                    ShareLink(item: export) { Label("Przekaż tekst do analizy do ChatGPT", systemImage: "square.and.arrow.up") }.disabled(text.isEmpty)
                    Button("Kopiuj tekst i instrukcję") { UIPasteboard.general.string = export }.disabled(text.isEmpty)
                    Button("Otwórz ChatGPT") { if let url = URL(string: "https://chatgpt.com/") { openURL(url) } }
                    Text("Udostępniasz wyłącznie tekst, nie zdjęcia. Nie wysyłaj poufnych danych bez uprawnień. Gdy ChatGPT nie jest w menu, skopiuj instrukcję i wklej ją ręcznie.").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $resultText).frame(minHeight: 90).font(.system(.caption, design: .monospaced))
                    Button("Wklej wynik ze schowka") { resultText = UIPasteboard.general.string ?? "" }
                    Button("Sprawdź wynik ChatGPT") { importResult() }.disabled(resultText.isEmpty || text.isEmpty)
                }.disabled(working || saving || ai.busy)
                if !error.isEmpty { Section { Text(error).font(.footnote).foregroundStyle(.orange) } }
                if analyzed {
                    Section("4. Propozycje (\(drafts.count))") {
                        if !detail.isEmpty { Text(detail).font(.subheadline) }
                        if drafts.isEmpty { Text("Brak pewnych propozycji. Możesz użyć ChatGPT lub dodać zadanie ręcznie.") }
                        ForEach($drafts) { $d in
                            VStack(alignment: .leading, spacing: 8) {
                                if let linked = d.existingID, let existing = s.data.tasks.first(where: { $0.id == linked }) {
                                    Label("Już zapisane: \(existing.title)\(existing.done ? " (wykonane)" : "")", systemImage: "link").foregroundStyle(.mint)
                                } else { Toggle("Dodaj zadanie", isOn: $d.selected) }
                                TextField("Tytuł zadania", text: $d.title, axis: .vertical)
                                Picker("Priorytet", selection: $d.priority) { ForEach(TaskPriority.allCases) { Text($0.label).tag($0) } }
                                Text("Odpowiedzialny: " + (d.owner ?? "Nieustalony")).font(.caption)
                                Toggle("Termin", isOn: Binding(get: { d.due != nil }, set: { v in d.due = v ? Date().addingTimeInterval(3600) : nil; d.dateOnly = false }))
                                if d.due != nil {
                                    Toggle("Tylko dzień (bez przypomnienia)", isOn: $d.dateOnly)
                                    DatePicker("Termin", selection: Binding(get: { d.due ?? Date() }, set: { d.due = $0 }), displayedComponents: d.dateOnly ? [.date] : [.date, .hourAndMinute])
                                }
                                Text(d.context).font(.caption)
                                Text("Źródło: „\(d.evidence)”").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                if !MeetingAnalysis.evidenceMatches(d.evidence, transcript: text) { Label("Sprawdź cytat — nie znaleziono go w tekście.", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                            }.disabled(d.existingID != nil)
                        }
                        Button("Dodaj własną propozycję") { drafts.append(MeetingDraft(title: "", owner: "Mariusz", due: nil, dateOnly: false, context: "Dodane ręcznie na podstawie źródła", evidence: String(text.prefix(300)), existingID: nil, selected: true)) }
                    }.disabled(working || saving || ai.busy)
                }
            }.navigationTitle("Zadania ze zdjęć").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() }.disabled(working || saving || ai.busy) }
                    ToolbarItem(placement: .confirmationAction) { Button(saving ? "Zapisuję…" : "Zapisz") { Task { await save() } }.disabled(!canSave || working || saving || ai.busy || s.busy || s.recording) }
                }
                .onChange(of: date) { _, _ in invalidate() }
                .onChange(of: picked) { _, items in if !items.isEmpty { Task { await load(items) } } }
                .fullScreenCover(isPresented: $camera) { JaraCamera(receive: { bytes in Task { await addCamera(bytes) } }, close: { camera = false }).ignoresSafeArea() }
        }.interactiveDismissDisabled(working || saving || ai.busy || !photos.isEmpty || !text.isEmpty)
    }
    private func invalidate() { drafts = []; analyzed = false; detail = ""; resultText = ""; id = UUID() }
    private func analyzeLocal() {
        drafts = PhotoTaskLogic.local(text, date: date, tasks: s.data.tasks); analyzed = true; detail = "Analiza lokalna — zaznacz właściwe zadania."; error = ""
    }
    private func importResult() {
        do { let r = try PhotoTaskLogic.parse(resultText, id: id); drafts = try MeetingAnalysis.proposals(r, tasks: s.data.tasks, transcript: text); analyzed = true; detail = r.summary; error = "" }
        catch { self.error = error.localizedDescription }
    }
    @MainActor private func load(_ items: [PhotosPickerItem]) async {
        guard !working else { return }; working = true; error = ""; defer { working = false; picked = [] }
        var failures = 0
        for item in items.prefix(max(0, 8 - photos.count)) {
            do { guard let data = try await item.loadTransferable(type: Data.self) else { throw MeetingAnalysis.error("Brak danych zdjęcia.") }; let jpg = try await Task.detached(priority: .userInitiated) { try PhotoOCR.jpeg(data) }.value; photos.append(jpg) }
            catch { failures += 1 }
        }
        await readImages()
        if failures > 0 { error += " Nie udało się wczytać \(failures) zdjęć." }
    }
    @MainActor private func addCamera(_ data: Data) async {
        guard !working, photos.count < 8 else { return }; working = true; error = ""; defer { working = false }
        do { let jpg = try await Task.detached(priority: .userInitiated) { try PhotoOCR.jpeg(data) }.value; photos.append(jpg); await readImages() }
        catch { self.error = error.localizedDescription }
    }
    @MainActor private func recognize() async { guard !working else { return }; working = true; defer { working = false }; await readImages() }
    @MainActor private func readImages() async {
        invalidate(); text = ""; let input = photos
        do { text = try await Task.detached(priority: .userInitiated) { try PhotoOCR.text(input) }.value; analyzeLocal(); if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { error = "Nie wykryto tekstu. Spróbuj wyraźniejszego zdjęcia." } }
        catch { self.error = error.localizedDescription }
    }
    @MainActor private func save() async {
        saving = true; defer { saving = false }
        do { let count = try await s.commitPhoto(drafts: drafts, id: id, date: date, images: photos, text: text); if count > 0 { s.todayOnly = false; s.taskFilterReset += 1; dismiss() } else { error = "Nie dodano zadań — sprawdź duplikaty i zaznaczenia." } }
        catch { self.error = error.localizedDescription }
    }
}

struct PhotoOriginView: View {
    @EnvironmentObject var s: JaraStore
    let origin: PhotoTaskOrigin
    var body: some View {
        Form {
            Section("Źródło") { Text(origin.date.formatted(date: .long, time: .shortened)); Text(origin.context); Text(origin.evidence).textSelection(.enabled) }
            if !origin.files.isEmpty { Section("Zdjęcia źródłowe") { ForEach(origin.files, id: \.self) { file in
                if let url = s.photoURL(file), let image = UIImage(contentsOfFile: url.path) { Image(uiImage: image).resizable().scaledToFit(); ShareLink(item: url) { Label("Udostępnij zdjęcie", systemImage: "square.and.arrow.up") } }
                else { Text("Zdjęcie niedostępne").foregroundStyle(.secondary) }
            } } }
            Section("Odczytany tekst") { Text(origin.text).textSelection(.enabled) }
        }.navigationTitle("Źródło zadania")
    }
}
