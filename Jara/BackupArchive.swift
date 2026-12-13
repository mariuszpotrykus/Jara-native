import Foundation

// Portable, uncompressed USTAR. Stream media rather than loading entire recordings into RAM.
enum BackupArchive {
    enum Failure: Error, LocalizedError {
        case invalidName, tooLarge, changedFile, empty
        var errorDescription: String? {
            switch self {
            case .invalidName: return "Nieobsługiwana nazwa pliku kopii."
            case .tooLarge: return "Plik przekracza limit formatu TAR (8 GiB)."
            case .changedFile: return "Dane zmieniły się podczas eksportu. Ponów po zakończeniu edycji."
            case .empty: return "Brak plików do eksportu."
            }
        }
    }
    static func header(name: String, size: UInt64, modified: UInt64 = 0) throws -> Data {
        let nameBytes = Array(name.utf8)
        guard !nameBytes.isEmpty, nameBytes.count <= 100, !name.contains("/"), !name.contains("\\"), name != ".", name != "..", !nameBytes.contains(0) else { throw Failure.invalidName }
        guard size <= 0o77777777777, modified <= 0o77777777777 else { throw Failure.tooLarge }
        var bytes = [UInt8](repeating: 0, count: 512)
        func put(_ value: [UInt8], _ offset: Int) { bytes.replaceSubrange(offset..<offset+value.count, with: value) }
        func octal(_ number: UInt64, _ offset: Int, _ length: Int) {
            let digits = String(number, radix: 8)
            put(Array((String(repeating: "0", count: length - 1 - digits.count) + digits).utf8), offset)
        }
        put(nameBytes, 0); octal(0o600, 100, 8); octal(0, 108, 8); octal(0, 116, 8)
        octal(size, 124, 12); octal(modified, 136, 12)
        put(Array(repeating: 32, count: 8), 148); bytes[156] = 48
        put(Array("ustar".utf8), 257); put(Array("00".utf8), 263)
        let sum = bytes.reduce(0) { $0 + UInt64($1) }
        octal(sum, 148, 7); bytes[155] = 32
        return Data(bytes)
    }
    static func export(folder: URL, destination: URL? = nil) throws -> URL {
        let fm = FileManager.default
        let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles]).filter {
            let v = try $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            return v.isRegularFile == true && v.isSymbolicLink != true && ["json", "m4a", "jpg"].contains($0.pathExtension.lowercased())
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { throw Failure.empty }
        let output = destination ?? fm.temporaryDirectory.appendingPathComponent("JARA-kopia-\(UUID().uuidString).tar")
        guard !fm.fileExists(atPath: output.path), fm.createFile(atPath: output.path, contents: nil) else { throw CocoaError(.fileWriteFileExists) }
        do {
            #if os(iOS)
            try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: output.path)
            #endif
            let writer = try FileHandle(forWritingTo: output)
            defer { try? writer.close() }
            for file in files {
                let before = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                guard let size = before.fileSize, size >= 0 else { throw Failure.changedFile }
                let seconds = before.contentModificationDate?.timeIntervalSince1970 ?? 0
                try writer.write(contentsOf: header(name: file.lastPathComponent, size: UInt64(size), modified: UInt64(max(0, seconds))))
                let reader = try FileHandle(forReadingFrom: file)
                defer { try? reader.close() }
                var left = size
                while left > 0 {
                    guard let chunk = try reader.read(upToCount: min(1_048_576, left)), !chunk.isEmpty else { throw Failure.changedFile }
                    try writer.write(contentsOf: chunk); left -= chunk.count
                }
                if let extra = try reader.read(upToCount: 1), !extra.isEmpty { throw Failure.changedFile }
                let after = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                guard before.fileSize == after.fileSize, before.contentModificationDate == after.contentModificationDate else { throw Failure.changedFile }
                let padding = (512 - size % 512) % 512
                if padding > 0 { try writer.write(contentsOf: Data(repeating: 0, count: padding)) }
            }
            try writer.write(contentsOf: Data(repeating: 0, count: 1024))
            try writer.synchronize()
            return output
        } catch { try? fm.removeItem(at: output); throw error }
    }
}
