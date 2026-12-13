import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @EnvironmentObject var s: JaraStore
    @State private var archive: URL?
    @State private var exporting = false
    @State private var error = ""
    @State private var choosing = false
    @State private var selected: URL?
    @State private var confirmRestore = false
    @State private var confirmDelete = false
    @State private var restoring = false
    @State private var previousArchive: URL?
    var body: some View {
        Form {
            Section("Stan danych") {
                Label(s.storageBlocked ? "Zapis zablokowany" : "Zapis lokalny aktywny", systemImage: s.storageBlocked ? "exclamationmark.triangle" : "checkmark.shield")
                    .foregroundStyle(s.storageBlocked ? Color.red : Color.mint)
                if !s.recoveryStatus.isEmpty { Text(s.recoveryStatus).font(.footnote) }
                Text("JARA zachowuje do dwóch poprzednich poprawnych wersji indeksu zadań, notatek, rozmów, spotkań i czatu. Przy uszkodzeniu indeksu próbuje odzyskać dane bez niszczenia uszkodzonego pliku.").font(.footnote)
            }
            Section("Kopia na zewnątrz telefonu") {
                Button { exporting = true; error = ""; Task { @MainActor in
                    defer { exporting = false }
                    do {
                        let new = try await s.exportBackup()
                        if let old = archive { try? FileManager.default.removeItem(at: old) }
                        archive = new
                    } catch { self.error = error.localizedDescription }
                } } label: { Label(exporting ? "Tworzenie kopii…" : "Przygotuj pełną kopię plików", systemImage: "archivebox") }
                    .disabled(exporting || s.recording || s.busy)
                if exporting { ProgressView() }
                if let archive {
                    ShareLink(item: archive) { Label("Zapisz lub udostępnij kopię TAR", systemImage: "square.and.arrow.up") }
                    Button("Usuń tymczasową kopię", role: .destructive) { try? FileManager.default.removeItem(at: archive); self.archive = nil }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                Text("Kopia TAR zawiera pliki danych, zapisane audio i zdjęcia. Nie zawiera tokenów logowania ani pobranych modeli. Zapisz ją w aplikacji Pliki lub przenieś na komputer. Możesz otworzyć ją np. w 7-Zip.").font(.footnote)
                Text("Archiwum nie jest szyfrowane. Może zawierać poufne rozmowy i dokumenty; przechowuj je w bezpiecznym miejscu. Nie usuwaj aplikacji przed zabezpieczeniem kopii.").font(.footnote).foregroundStyle(.orange)
            }
            Section("Przywróć kopię TAR") {
                Button { choosing = true; error = "" } label: { Label("Wybierz kopię z Plików", systemImage: "arrow.uturn.backward.circle") }
                    .disabled(s.busy || s.recording || s.hasPreRestoreCopy || restoring)
                if restoring { ProgressView("Weryfikacja i przywracanie…") }
                Text("Import zastępuje dane JARY, nie łączy ich. Najpierw weryfikuje archiwum, a poprzednią bazę i media zachowuje osobno. Potrzebne jest dodatkowe miejsce na rozpakowanie. Nie importuj podczas nagrania.").font(.footnote)
                if s.hasPreRestoreCopy {
                    Label("Zachowano dane sprzed ostatniego importu", systemImage: "shield.checkered")
                    Button("Przygotuj eksport poprzednich danych") { Task { @MainActor in
                        do { let next = try await s.exportPreRestoreCopy(); if let previousArchive { try? FileManager.default.removeItem(at: previousArchive) }; previousArchive = next }
                        catch { self.error = error.localizedDescription }
                    } }.disabled(s.busy || s.recording)
                    if let previousArchive { ShareLink(item: previousArchive) { Label("Zapisz poprzednie dane do Plików", systemImage: "square.and.arrow.up") } }
                    Button("Usuń zachowaną kopię sprzed importu", role: .destructive) { confirmDelete = true }.disabled(s.busy || s.recording || s.storageBlocked)
                    Text("Przed kolejnym importem wyeksportuj i usuń poprzednią kopię, jeśli nie jest już potrzebna.").font(.caption)
                }
            }
        }.navigationTitle("Bezpieczeństwo danych")
            .fileImporter(isPresented: $choosing, allowedContentTypes: [UTType(filenameExtension: "tar") ?? .data]) { result in
                do { selected = try result.get(); confirmRestore = true }
                catch { self.error = error.localizedDescription }
            }
            .confirmationDialog("Zastąpić bieżące dane kopią?", isPresented: $confirmRestore, titleVisibility: .visible) {
                Button("Sprawdź i przywróć", role: .destructive) {
                    guard let source = selected else { return }; restoring = true
                    Task { @MainActor in
                        defer { restoring = false; selected = nil }
                        do { try await s.restoreBackup(source) } catch { self.error = error.localizedDescription }
                    }
                }
                Button("Anuluj", role: .cancel) { selected = nil }
            } message: { Text("Aktualne dane zostaną zachowane w osobnej kopii na telefonie.") }
            .confirmationDialog("Trwale usunąć poprzednią kopię?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Usuń", role: .destructive) { do { try s.deletePreRestoreCopy() } catch { self.error = error.localizedDescription } }
                Button("Anuluj", role: .cancel) {}
            }

    }
}
