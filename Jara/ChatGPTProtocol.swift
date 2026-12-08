import Foundation

enum ChatGPTWire {
    static let resource = "https://api.openai.com/v1"
    static let planScope = "chatgpt.tokens.use.direct"
    static func error(_ message: String) -> NSError { NSError(domain: "JaraChatGPT", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    static func b64(_ data: Data) -> String { data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static func unb64(_ text: String) -> Data? {
        let s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: s + String(repeating: "=", count: (4 - s.count % 4) % 4))
    }
    static func form(_ fields: [String:String]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(fields.sorted(by: { $0.key < $1.key }).map { "\($0.key.addingPercentEncoding(withAllowedCharacters: allowed)!)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed)!)" }.joined(separator: "&").utf8)
    }
    static func callback(_ url: URL, state: String, previous: String?) throws -> (code: String, client: String) {
        guard url.scheme == "http", url.host == "127.0.0.1", url.path == "/auth/callback", let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { throw error("Nieprawidłowy adres zwrotny.") }
        func one(_ name: String) -> String? { let vals = items.filter { $0.name == name }; return vals.count == 1 ? vals[0].value : nil }
        guard one("state") == state else { throw error("Niezgodny stan autoryzacji.") }
        guard !items.contains(where: { $0.name == "error" }) else { throw error("Logowanie anulowane lub odmowa dostępu.") }
        guard let code = one("code"), !code.isEmpty, let client = one("client_id") ?? previous, client.hasPrefix("oaiapp_"), previous == nil || previous == client, items.filter({ $0.name == "client_id" }).count <= 1 else { throw error("Brak kodu lub prawidłowej rejestracji klienta.") }
        return (code, client)
    }
    static func requestBody(model: String, prompt: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["model":model, "input":[["role":"user","content":prompt]], "store":false, "stream":true])
    }
    static func hasPermission(_ scopes: String) -> Bool { scopes.split(whereSeparator: { $0.isWhitespace }).contains(Substring(planScope)) }
    struct Stream {
        var text = ""; var completed = false
        mutating func receive(_ data: String) throws {
            guard !data.isEmpty, data != "[DONE]" else { return }
            guard let obj = (try? JSONSerialization.jsonObject(with: Data(data.utf8))) as? [String:Any], let type = obj["type"] as? String else { throw ChatGPTWire.error("Nieprawidłowe zdarzenie JSON w strumieniu ChatGPT.") }
            if ["response.failed", "response.incomplete", "error"].contains(type) {
                let response = obj["response"] as? [String:Any]; let err = response?["error"] as? [String:Any] ?? obj["error"] as? [String:Any]
                let code = err?["code"] as? String ?? obj["code"] as? String ?? type
                throw ChatGPTWire.error("ChatGPT: \(ChatGPTWire.safeCode(code)). Sprawdź limity lub ponów ręcznie.")
            }
            if type == "response.output_text.delta", let delta = obj["delta"] as? String { text += delta; guard text.utf8.count <= 2_000_000 else { throw ChatGPTWire.error("Wynik zbyt duży.") } }
            if type == "response.completed" { completed = true }
        }
        func finish() throws -> String { guard completed, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ChatGPTWire.error("Brak kompletnej odpowiedzi ChatGPT.") }; return text }
    }
    // SSE must preserve blank lines. AsyncLineSequence is not a reliable SSE framer.
    struct SSE {
        private var line = Data()
        private var fields: [String] = []
        private var eventBytes = 0
        private var skipLF = false
        private var firstLine = true
        private(set) var stream = Stream()
        var completed: Bool { stream.completed }
        mutating func push(_ byte: UInt8) throws {
            if skipLF { skipLF = false; if byte == 10 { return } }
            if byte == 13 || byte == 10 {
                try endLine()
                if byte == 13 { skipLF = true }
            } else {
                line.append(byte)
                guard line.count <= 4_000_000 else { throw ChatGPTWire.error("Za długa linia odpowiedzi SSE.") }
            }
        }
        private mutating func endLine() throws {
            guard var value = String(data: line, encoding: .utf8) else { throw ChatGPTWire.error("Nieprawidłowe kodowanie UTF-8 odpowiedzi.") }
            line.removeAll(keepingCapacity: true)
            if firstLine { firstLine = false; if value.hasPrefix("\u{FEFF}") { value.removeFirst() } }
            if value.isEmpty {
                if !fields.isEmpty { try stream.receive(fields.joined(separator: "\n")) }
                fields.removeAll(keepingCapacity: true); eventBytes = 0; return
            }
            if value == "data" || value.hasPrefix("data:") {
                var field = value == "data" ? "" : String(value.dropFirst(5))
                if field.hasPrefix(" ") { field.removeFirst() }
                eventBytes += field.utf8.count + 1
                guard eventBytes <= 4_000_000 else { throw ChatGPTWire.error("Zdarzenie SSE jest zbyt duże.") }
                fields.append(field)
            }
        }
        func finish() throws -> String { try stream.finish() }
    }
    static func safeCode(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.:")
        return !value.isEmpty && value.utf8.count <= 160 && value.unicodeScalars.allSatisfy { allowed.contains($0) } ? value : "nieznany"
    }
    static func mediaType(_ contentType: String?) -> String {
        (contentType?.components(separatedBy: ";").first ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    // The official direct plan-usage route may omit Content-Type on valid SSE.
    // A missing header alone is not success: the parser still requires response.completed.
    static func canReadSSE(status: Int, contentType: String?) -> Bool {
        let media = mediaType(contentType)
        return (200..<300).contains(status) && (media.isEmpty || media == "text/event-stream")
    }
    static func responseDiagnostic(status: Int, contentType: String?, requestID: String?, body: Data) -> String {
        let media = mediaType(contentType)
        let format: String
        switch media {
        case "": format = "brak Content-Type"
        case "text/event-stream": format = "SSE"
        case "application/json": format = "JSON"
        case "text/html": format = "HTML"
        case "application/octet-stream", "text/plain": format = media
        default: format = "inny Content-Type"
        }
        var detail = "ChatGPT HTTP \(status), format: \(format)"
        if let obj = (try? JSONSerialization.jsonObject(with: body)) as? [String:Any] {
            if let error = obj["error"] as? [String:Any], let code = error["code"] as? String { detail += ", kod: \(safeCode(code))" }
            else if obj["detail"] != nil { detail += ", odpowiedź typu detail" }
            else if obj["error"] != nil { detail += ", odpowiedź typu error" }
        }
        if let requestID { detail += ", ID: \(safeCode(requestID))" }
        return detail + ". Sprawdź uprawnienia, model lub limity."
    }
    // PKCS#1 RSA public key encoding from JWK modulus and exponent.
    static func rsaDER(n: Data, e: Data) -> Data {
        func tlv(_ tag: UInt8, _ body: Data) -> Data {
            var out = Data([tag]); var count = body.count
            if count < 128 { out.append(UInt8(count)) } else { var bytes: [UInt8] = []; while count > 0 { bytes.insert(UInt8(count & 255), at: 0); count >>= 8 }; out.append(0x80 | UInt8(bytes.count)); out.append(contentsOf: bytes) }
            out.append(body); return out
        }
        func integer(_ value: Data) -> Data { var b = Data(value.drop(while: { $0 == 0 })); if b.isEmpty || (b.first! & 0x80) != 0 { b.insert(0, at: 0) }; return tlv(2,b) }
        return tlv(0x30,integer(n) + integer(e))
    }
}
