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
            guard let obj = try JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String:Any], let type = obj["type"] as? String else { throw ChatGPTWire.error("Nieprawidłowe zdarzenie odpowiedzi.") }
            if ["response.failed", "response.incomplete", "error"].contains(type) {
                let response = obj["response"] as? [String:Any]; let err = response?["error"] as? [String:Any] ?? obj["error"] as? [String:Any]
                let code = err?["code"] as? String ?? obj["code"] as? String ?? type
                throw ChatGPTWire.error("ChatGPT: \(code). Sprawdź limity lub ponów ręcznie.")
            }
            if type == "response.output_text.delta", let delta = obj["delta"] as? String { text += delta; guard text.utf8.count <= 2_000_000 else { throw ChatGPTWire.error("Wynik zbyt duży.") } }
            if type == "response.completed" { completed = true }
        }
        func finish() throws -> String { guard completed, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ChatGPTWire.error("Brak kompletnej odpowiedzi ChatGPT.") }; return text }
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
