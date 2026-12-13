import Foundation

// Accept only regular, flat USTAR files produced by JARA. Stage everything before replacing anything.
enum BackupRestore {
    struct Failure: LocalizedError { var errorDescription: String?; init(_ text: String) { errorDescription = text } }
    static func safeName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 100 && !name.hasPrefix(".") &&
        name.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45, 46, 95].contains($0) } &&
        ["json", "m4a", "jpg"].contains(URL(fileURLWithPath: name).pathExtension.lowercased())
    }
    static func field(_ block: [UInt8], _ start: Int, _ count: Int) -> String? {
        let bytes = block[start..<start+count].prefix(while: { $0 != 0 })
        return String(bytes: bytes, encoding: .ascii)
    }
    static func octal(_ block: [UInt8], _ start: Int, _ count: Int) -> UInt64? {
        guard let value = field(block, start, count)?.trimmingCharacters(in: .whitespaces), !value.isEmpty,
              value.utf8.allSatisfy({ (48...55).contains($0) }) else { return nil }
        return UInt64(value, radix: 8)
    }
    static func readExactly(_ reader: FileHandle, _ count: Int) throws -> Data {
        var result = Data()
        while result.count < count {
            guard let next = try reader.read(upToCount: count-result.count), !next.isEmpty else { throw Failure("Niepełne archiwum TAR.") }
            result.append(next)
        }
        return result
    }
    static func unpack(_ source: URL, to stage: URL) throws -> Stored {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: stage.path) else { throw Failure("Katalog roboczy już istnieje.") }
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        do {
            let reader = try FileHandle(forReadingFrom: source); defer { try? reader.close() }
            var names = Set<String>(), seen = Set<String>()
            while true {
                let block = [UInt8](try readExactly(reader, 512))
                if block.allSatisfy({ $0 == 0 }) {
                    guard try readExactly(reader, 512).allSatisfy({ $0 == 0 }) else { throw Failure("Niepoprawne zakończenie TAR.") }
                    while let tail = try reader.read(upToCount: 65536), !tail.isEmpty {
                        guard tail.allSatisfy({ $0 == 0 }) else { throw Failure("Nadmiarowe dane w archiwum.") }
                    }
                    break
                }
                let sum = block.enumerated().reduce(UInt64(0)) { $0 + UInt64((148..<156).contains($1.offset) ? 32 : $1.element) }
                guard octal(block,148,8) == sum, field(block,257,6) == "ustar", block[156] == 48 || block[156] == 0,
                      block[345..<500].allSatisfy({ $0 == 0 }),
                      let name = field(block,0,100), safeName(name), seen.insert(name.lowercased()).inserted,
                      let size = octal(block,124,12), size <= 0o77777777777, names.count < 100_000 else { throw Failure("Nieobsługiwany lub uszkodzony wpis TAR.") }
                names.insert(name)
                let url = stage.appendingPathComponent(name)
                guard fm.createFile(atPath: url.path, contents: nil) else { throw Failure("Nie można utworzyć pliku kopii.") }
                #if os(iOS)
                try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
                #endif
                let writer = try FileHandle(forWritingTo: url)
                do {
                    var left = size
                    while left > 0 {
                        let chunk = try readExactly(reader, Int(min(left, 1_048_576)))
                        try writer.write(contentsOf: chunk); left -= UInt64(chunk.count)
                    }
                    try writer.synchronize(); try writer.close()
                } catch { try? writer.close(); throw error }
                let padding = Int((512 - size % 512) % 512)
                guard try readExactly(reader, padding).allSatisfy({ $0 == 0 }) else { throw Failure("Niepoprawne wyrównanie TAR.") }
            }
            guard names.contains("state.json"), !names.contains("recording-journal.json") else { throw Failure("Brak indeksu lub kopia zawiera niedokończone nagranie. Najpierw odzyskaj sesję w starej instalacji.") }
            let index = stage.appendingPathComponent("state.json")
            guard ((try index.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? Int.max) <= 128 * 1024 * 1024 else { throw Failure("Indeks kopii jest zbyt duży.") }
            let stored = try RecoveryLogic.decode(Data(contentsOf: index))
            try validate(stored, names: names)
            // Old snapshots can refer to removed media; never use unvalidated historical indices after import.
            for name in RecoveryLogic.snapshotNames where names.contains(name) { try fm.removeItem(at: stage.appendingPathComponent(name)) }
            return stored
        } catch { try? fm.removeItem(at: stage); throw error }
    }
    static func validate(_ data: Stored, names: Set<String>) throws {
        func unique(_ ids: [UUID]) -> Bool { Set(ids).count == ids.count }
        guard unique(data.tasks.map(\.id)), unique(data.conversations.map(\.id)), unique((data.meetings ?? []).map(\.id)), unique((data.personalNotes ?? []).map(\.id)), unique((data.plannedMeetings ?? []).map(\.id)), unique((data.projects ?? []).map(\.id)), unique((data.chatHistory ?? []).map(\.id)) else { throw Failure("Kopia zawiera powtórzone identyfikatory.") }
        let audio = data.conversations.map(\.file)
        let photos = data.tasks.flatMap { $0.photoOrigin?.files ?? [] }
        guard audio.allSatisfy({ safeName($0) && $0.hasSuffix(".m4a") && names.contains($0) }),
              photos.allSatisfy({ safeName($0) && $0.hasPrefix("photo-") && $0.hasSuffix(".jpg") && names.contains($0) }) else { throw Failure("Brak pliku audio lub zdjęcia albo niepoprawne odwołanie w indeksie.") }
    }
    static func rollbackURL(_ folder: URL) -> URL { folder.deletingLastPathComponent().appendingPathComponent("Jara-before-restore", isDirectory: true) }
    static func recoverInterruptedSwap(_ folder: URL) throws {
        let fm = FileManager.default, old = rollbackURL(folder)
        if !fm.fileExists(atPath: folder.path), fm.fileExists(atPath: old.path) { try fm.moveItem(at: old, to: folder) }
    }
    // Same-volume rename. If the second move fails, restore the original directory.
    static func install(_ stage: URL, at folder: URL) throws {
        let fm = FileManager.default, old = rollbackURL(folder)
        guard !fm.fileExists(atPath: old.path) else { throw Failure("Zachowano wcześniejszą kopię sprzed importu. Najpierw wyeksportuj ją lub usuń w ustawieniach.") }
        try fm.moveItem(at: folder, to: old)
        do { try fm.moveItem(at: stage, to: folder) }
        catch { try? recoverInterruptedSwap(folder); throw error }
    }
}
