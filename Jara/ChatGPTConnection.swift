import Foundation
import SwiftUI
import AuthenticationServices
import Network
import CryptoKit
import Security
import UIKit

// Experimental local-client registration: loopback only, no API key or embedded password.
private final class JaraLoopback {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "pl.jara.oauth.loopback")
    private var delivered = false
    func start(ready: @escaping (UInt16) -> Void, result: @escaping (Result<URL,Error>) -> Void) throws {
        let p = NWParameters.tcp
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let l = try NWListener(using: p); listener = l
        l.stateUpdateHandler = { [weak l] state in
            switch state { case .ready: if let port = l?.port?.rawValue { ready(port) }; case .failed(let err): result(.failure(err)); default: break }
        }
        l.newConnectionHandler = { [weak self] conn in
            guard let self else { conn.cancel(); return }
            conn.start(queue: self.queue)
            self.read(conn, data: Data(), result: result)
        }
        l.start(queue: queue)
    }
    private func read(_ conn: NWConnection, data: Data, result: @escaping (Result<URL,Error>) -> Void) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] bytes, _, end, err in
            guard let self else { conn.cancel(); return }
            var buffer = data; if let bytes { buffer.append(bytes) }
            guard buffer.count <= 32768, err == nil else { conn.cancel(); return }
            guard let str = String(data: buffer, encoding: .utf8), str.contains("\r\n\r\n") else { if end { conn.cancel() } else { self.read(conn, data: buffer, result: result) }; return }
            let line = str.components(separatedBy: "\r\n")[0].split(separator: " ")
            let url = line.count == 3 && line[0] == "GET" ? URL(string: "http://127.0.0.1" + String(line[1])) : nil
            let valid = url?.path == "/auth/callback" && !self.delivered
            if valid { self.delivered = true }
            let msg = valid ? "Return to JARA to finish sign-in." : "Not found."
            let http = "HTTP/1.1 \(valid ? "200 OK" : "404 Not Found")\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: \(msg.utf8.count)\r\n\r\n\(msg)"
            conn.send(content: Data(http.utf8), completion: .contentProcessed { _ in conn.cancel(); if valid, let url { result(.success(url)) } })
        }
    }
    func stop() { listener?.cancel(); listener = nil }
    deinit { listener?.cancel() }
}

private struct JaraOAuthSession: Codable {
    var client: String; var subject: String; var email: String; var idToken: String
    var access: String; var refresh: String; var scope: String; var expiry: Date
}
private enum JaraKeychain {
    static let key = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"pl.jara.personal.native.chatgpt", kSecAttrAccount as String:"session"] as [String:Any]
    static func read() -> JaraOAuthSession? { var q = key; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne; var out: CFTypeRef?; guard SecItemCopyMatching(q as CFDictionary,&out) == errSecSuccess, let d = out as? Data else { return nil }; return try? JSONDecoder().decode(JaraOAuthSession.self,from:d) }
    static func save(_ value: JaraOAuthSession) throws {
        let data = try JSONEncoder().encode(value)
        let status = SecItemUpdate(key as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if status == errSecItemNotFound { var q = key; q[kSecValueData as String] = data; q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly; guard SecItemAdd(q as CFDictionary,nil) == errSecSuccess else { throw ChatGPTWire.error("Nie można zapisać sesji w pęku kluczy.") } }
        else if status != errSecSuccess { throw ChatGPTWire.error("Nie można zaktualizować sesji.") }
    }
    static func clear() { SecItemDelete(key as CFDictionary) }
}
struct JaraAIModel: Codable, Identifiable { let slug: String; let display_name: String; let visibility: String?; var id: String { slug } }
@MainActor final class ChatGPTConnection: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published private(set) var busy = false
    @Published private(set) var status = "Nie połączono"
    @Published private(set) var models: [JaraAIModel] = []
    @Published var model = ""
    @Published private(set) var permitted = false
    @Published private(set) var email = ""
    private var session = JaraKeychain.read()
    private var loop: JaraLoopback?
    private var browser: ASWebAuthenticationSession?
    private var attempt: UUID?
    private var pendingRedirect: String?
    private let net = URLSession(configuration: .ephemeral)
    private var pendingClient: String? { session?.client ?? UserDefaults.standard.string(forKey: "jara.siwc.client") }
    private var host: String {
        if let h = UserDefaults.standard.string(forKey: "jara.siwc.host") { return h }
        let h = "urn:uuid:" + UUID().uuidString.lowercased(); UserDefaults.standard.set(h, forKey: "jara.siwc.host"); return h
    }
    override init() { super.init(); update() }
    private func update() { email = session?.email ?? ""; permitted = session.map { ChatGPTWire.hasPermission($0.scope) && !$0.access.isEmpty } ?? false; status = permitted ? "Połączono – uprawnienie do planu" : (session == nil ? "Nie połączono" : "Brak zgody na korzystanie z planu") }
    private func random() throws -> String { var b = [UInt8](repeating: 0, count: 32); guard b.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!) }) == errSecSuccess else { throw ChatGPTWire.error("Nie można utworzyć bezpiecznej sesji.") }; return ChatGPTWire.b64(Data(b)) }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }) ?? ASPresentationAnchor() }
    func signIn() {
        guard !busy else { return }; busy = true; status = "Oczekiwanie na logowanie…"
        do {
            let state = try random(), nonce = try random(), verifier = try random(), id = UUID(), previous = pendingClient
            attempt = id
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 180_000_000_000)
                if let self, self.attempt == id { self.cancelLogin("Nie odebrano odpowiedzi na lokalnym adresie. Spróbuj ponownie albo użyj ręcznej analizy.") }
            }
            let server = JaraLoopback(); loop = server
            try server.start(ready: { [weak self] port in Task { @MainActor in
                guard let self, self.attempt == id else { return }
                let redirect = "http://127.0.0.1:\(port)/auth/callback"
                self.pendingRedirect = redirect
                var fields = ["client_id":previous ?? "dynamic_agent_client", "ext_agent_host_id":self.host, "response_type":"code", "redirect_uri":redirect, "scope":"openid profile email offline_access resource.invoke chatgpt.tokens.use.direct", "resource":ChatGPTWire.resource,"state":state,"nonce":nonce,"code_challenge_method":"S256","code_challenge":ChatGPTWire.b64(Data(SHA256.hash(data: Data(verifier.utf8))))]
                if previous == nil { fields["agent_name_hint"] = "JARA AI" }
                else if let saved = self.session, !saved.idToken.isEmpty { fields["id_token_hint"] = saved.idToken }
                var url = URLComponents(string:"https://auth.openai.com/api/accounts/authorize")!; url.queryItems = fields.map { URLQueryItem(name:$0.key,value:$0.value) }
                let auth = ASWebAuthenticationSession(url: url.url!, callbackURLScheme:nil) { [weak self] _, err in Task { @MainActor in if let self, self.attempt == id, err != nil { self.cancelLogin("Logowanie przerwane. Możesz ponowić próbę.") } } }
                auth.presentationContextProvider = self; self.browser = auth
                if !auth.start() { self.cancelLogin("Nie udało się otworzyć logowania.") }
            } }, result: { [weak self] value in Task { @MainActor in
                guard let self, self.attempt == id else { return }
                self.attempt = nil; self.status = "Weryfikacja konta…"; self.loop?.stop(); self.loop = nil; self.browser?.cancel(); self.browser = nil
                defer { self.busy = false }
                do {
                    let url = try value.get(); let callback = try ChatGPTWire.callback(url,state:state,previous:previous)
                    // The loopback server strips the port when parsing, so retrieve the exact issued port from its retained endpoint below.
                    guard let redirect = self.pendingRedirect else { throw ChatGPTWire.error("Brak adresu zwrotnego sesji.") }
                    UserDefaults.standard.set(callback.client,forKey:"jara.siwc.client")
                    let obj = try await self.token(["grant_type":"authorization_code","client_id":callback.client,"code":callback.code,"code_verifier":verifier,"redirect_uri":redirect,"resource":ChatGPTWire.resource])
                    guard let raw = obj["id_token"] as? String else { throw ChatGPTWire.error("Brak tokenu tożsamości.") }
                    let claims = try await self.verify(raw, client:callback.client,nonce:nonce)
                    guard let subject = claims["sub"] as? String, !subject.isEmpty, (self.session?.subject ?? UserDefaults.standard.string(forKey:"jara.siwc.subject") ?? subject) == subject else { throw ChatGPTWire.error("Niezgodna tożsamość konta.") }
                    let new = try self.makeSession(obj, client:callback.client,subject:subject,email:claims["email"] as? String ?? "Konto ChatGPT",idToken:raw,old:nil)
                    try JaraKeychain.save(new); UserDefaults.standard.set(subject, forKey:"jara.siwc.subject"); self.session = new; self.models = []; self.model = ""; self.update()
                } catch { self.status = error.localizedDescription }
                self.pendingRedirect = nil
            } })
        } catch { cancelLogin(error.localizedDescription) }
    }
    func cancelLogin(_ message: String = "Logowanie anulowane.") { attempt = nil; loop?.stop(); loop = nil; browser?.cancel(); browser = nil; busy = false; self.pendingRedirect = nil; status = message }
    private func http(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await net.data(for:request)
        guard let r = response as? HTTPURLResponse else { throw ChatGPTWire.error("Brak odpowiedzi HTTP.") }
        guard (200..<300).contains(r.statusCode) else {
            let obj = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
            let e = (obj?["error"] as? [String:Any])?["code"] as? String ?? obj?["error"] as? String ?? ""
            throw ChatGPTWire.error("HTTP \(r.statusCode) \(e). Sprawdź połączenie lub limity w ChatGPT.")
        }; return data
    }
    private func token(_ fields:[String:String]) async throws -> [String:Any] {
        var r = URLRequest(url:URL(string:"https://auth.openai.com/api/accounts/oauth/token")!); r.httpMethod="POST"; r.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type"); r.httpBody=ChatGPTWire.form(fields)
        guard let obj = try JSONSerialization.jsonObject(with:await http(r)) as? [String:Any] else { throw ChatGPTWire.error("Nieprawidłowa odpowiedź logowania.") }; return obj
    }
    private func makeSession(_ obj:[String:Any],client:String,subject:String,email:String,idToken:String,old:JaraOAuthSession?) throws -> JaraOAuthSession {
        guard let access = obj["access_token"] as? String, !access.isEmpty, let seconds = obj["expires_in"] as? Double, seconds > 0, (obj["token_type"] as? String)?.lowercased() == "bearer" else { throw ChatGPTWire.error("Nieprawidłowe dane sesji.") }
        return JaraOAuthSession(client:client,subject:subject,email:email,idToken:idToken,access:access,refresh:obj["refresh_token"] as? String ?? old?.refresh ?? "",scope:obj["scope"] as? String ?? old?.scope ?? "",expiry:Date().addingTimeInterval(seconds))
    }
    private func verify(_ jwt:String,client:String,nonce:String) async throws -> [String:Any] {
        let parts = jwt.split(separator:".",omittingEmptySubsequences:false).map(String.init)
        guard parts.count == 3, let h = ChatGPTWire.unb64(parts[0]), let p = ChatGPTWire.unb64(parts[1]), let sig = ChatGPTWire.unb64(parts[2]), let header = try JSONSerialization.jsonObject(with:h) as? [String:Any], header["alg"] as? String == "RS256", let kid = header["kid"] as? String, let claims = try JSONSerialization.jsonObject(with:p) as? [String:Any] else { throw ChatGPTWire.error("Nieobsługiwany token tożsamości.") }
        let discovery = try await http(URLRequest(url:URL(string:"https://auth.openai.com/.well-known/openid-configuration")!))
        guard let config = try JSONSerialization.jsonObject(with:discovery) as? [String:Any], config["issuer"] as? String == "https://auth.openai.com", let jwks = config["jwks_uri"] as? String, let url = URL(string:jwks), url.scheme == "https", url.host == "auth.openai.com" else { throw ChatGPTWire.error("Nie można zweryfikować wystawcy tokenu.") }
        let data = try await http(URLRequest(url:url))
        guard let root = try JSONSerialization.jsonObject(with:data) as? [String:Any], let keys = root["keys"] as? [[String:Any]], let key = keys.first(where: { $0["kid"] as? String == kid && $0["kty"] as? String == "RSA" }), let n = key["n"] as? String, let e = key["e"] as? String, let modulus = ChatGPTWire.unb64(n), let exponent = ChatGPTWire.unb64(e), let pub = SecKeyCreateWithData(ChatGPTWire.rsaDER(n:modulus,e:exponent) as CFData,[kSecAttrKeyType as String:kSecAttrKeyTypeRSA,kSecAttrKeyClass as String:kSecAttrKeyClassPublic] as CFDictionary,nil), SecKeyVerifySignature(pub,.rsaSignatureMessagePKCS1v15SHA256,Data((parts[0]+"."+parts[1]).utf8) as CFData,sig as CFData,nil) else { throw ChatGPTWire.error("Nieprawidłowy podpis tokenu.") }
        let aud = claims["aud"] as? [String] ?? [claims["aud"] as? String ?? ""]
        guard claims["iss"] as? String == "https://auth.openai.com", aud.contains(client), (aud.count == 1 || claims["azp"] as? String == client), claims["nonce"] as? String == nonce, let exp = claims["exp"] as? Double, exp > Date().timeIntervalSince1970 else { throw ChatGPTWire.error("Nieprawidłowe parametry tokenu.") }; return claims
    }
    private func access() async throws -> String {
        guard let old = session, permitted else { throw ChatGPTWire.error("Najpierw połącz ChatGPT i przyznaj dostęp do planu.") }
        if old.expiry > Date().addingTimeInterval(90) { return old.access }
        guard !old.refresh.isEmpty else { throw ChatGPTWire.error("Sesja wygasła. Zaloguj się ponownie.") }
        let obj = try await token(["grant_type":"refresh_token","client_id":old.client,"refresh_token":old.refresh,"resource":ChatGPTWire.resource])
        let new = try makeSession(obj,client:old.client,subject:old.subject,email:old.email,idToken:old.idToken,old:old); try JaraKeychain.save(new); session=new; update(); guard permitted else { throw ChatGPTWire.error("Brak zgody na plan.") }; return new.access
    }
    func loadModels() async {
        guard !busy else { return }; busy=true; defer { busy=false }
        do { let token = try await access(); var r = URLRequest(url:URL(string:ChatGPTWire.resource+"/models")!); r.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
            struct Catalog: Decodable { let models: [JaraAIModel] }
            models = try JSONDecoder().decode(Catalog.self,from:await http(r)).models.filter { $0.visibility == "list" }; if !models.contains(where: { $0.slug == model }) { model = models.first?.slug ?? "" }; status = models.isEmpty ? "Brak dostępnych modeli" : "Pobrano modele z konta"
        } catch { status=error.localizedDescription }
    }
    func ask(_ prompt:String) async throws -> String {
        guard !busy, permitted, !model.isEmpty, models.contains(where:{$0.slug==model}) else { throw ChatGPTWire.error("Połącz konto i pobierz modele przed analizą.") }; busy=true; defer { busy=false }
        let t=try await access(); var r=URLRequest(url:URL(string:ChatGPTWire.resource+"/responses")!); r.httpMethod="POST"; r.timeoutInterval=180; r.setValue("Bearer "+t,forHTTPHeaderField:"Authorization"); r.setValue("application/json",forHTTPHeaderField:"Content-Type"); r.setValue("text/event-stream",forHTTPHeaderField:"Accept"); r.httpBody=try ChatGPTWire.requestBody(model:model,prompt:prompt)
        let (bytes,response)=try await net.bytes(for:r)
        guard let http=response as? HTTPURLResponse else { throw ChatGPTWire.error("Brak odpowiedzi HTTP ChatGPT.") }
        let contentType=http.value(forHTTPHeaderField:"Content-Type")
        let requestID=http.value(forHTTPHeaderField:"x-request-id")
        let isSSE=contentType?.split(separator:";").first?.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() == "text/event-stream"
        guard (200..<300).contains(http.statusCode), isSSE else {
            var body=Data()
            for try await byte in bytes { body.append(byte); if body.count >= 32768 { break } }
            throw ChatGPTWire.error(ChatGPTWire.responseDiagnostic(status:http.statusCode,contentType:contentType,requestID:requestID,body:body))
        }
        var parser=ChatGPTWire.SSE()
        do {
            for try await byte in bytes { try parser.push(byte); if parser.completed { break } }
            return try parser.finish()
        } catch {
            let id=requestID.map { ", ID: \(ChatGPTWire.safeCode($0))" } ?? ""
            throw ChatGPTWire.error("HTTP \(http.statusCode), SSE\(id): \(error.localizedDescription)")
        }
    }
    func signOut() async {
        guard !busy else { return }; busy=true; defer { busy=false }; var revoked=false
        if let s=session,!s.refresh.isEmpty { do { let d=try await http(URLRequest(url:URL(string:"https://auth.openai.com/.well-known/openid-configuration")!)); if let config=try JSONSerialization.jsonObject(with:d) as? [String:Any], let endpoint=config["revocation_endpoint"] as? String,let u=URL(string:endpoint),u.scheme=="https",u.host=="auth.openai.com" { var r=URLRequest(url:u);r.httpMethod="POST";r.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type");r.httpBody=ChatGPTWire.form(["token":s.refresh,"token_type_hint":"refresh_token","client_id":s.client]); _=try await http(r); revoked=true } } catch {} }
        JaraKeychain.clear(); session=nil; models=[];model="";update(); if !revoked { status="Wylogowano lokalnie. Odwołaj dostęp w ustawieniach ChatGPT, jeśli chcesz zakończyć sesję zdalną." }
    }
}
