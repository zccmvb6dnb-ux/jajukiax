import Foundation
import CryptoKit

enum RouterError: Error, LocalizedError {
    case notFound
    case http(Int)
    case login(String)

    var errorDescription: String? {
        switch self {
        case .notFound: return "Stránka neexistuje"
        case .http(let c): return "HTTP \(c)"
        case .login(let m): return m
        }
    }
}

struct RawObj {
    let type: String
    let page: String
    let args: [String]
}

struct PageResult {
    let path: String
    let text: String
    let parsed: JSParser.Result
}

actor RouterClient {
    let base: String
    let user: String
    let password: String
    let pwMode: String
    private var cookie = "Cookie=body:Language:english:id=-1"
    private var loggedIn = false
    private let session: URLSession

    init(host: String, user: String, password: String, pwMode: String) {
        var h = host.trimmed
        if h.hasPrefix("http://") { h.removeFirst(7) }
        if h.hasPrefix("https://") { h.removeFirst(8) }
        while h.hasSuffix("/") { h.removeLast() }
        base = "http://" + h
        self.user = user
        self.password = password
        self.pwMode = pwMode
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.timeoutIntervalForRequest = 8
        c.timeoutIntervalForResource = 15
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: c)
    }

    private func request(_ path: String, form: [(String, String)]? = nil) async throws -> String {
        guard let url = URL(string: base + path) else { throw RouterError.http(0) }
        var r = URLRequest(url: url)
        r.setValue(cookie, forHTTPHeaderField: "Cookie")
        r.setValue(base + "/", forHTTPHeaderField: "Referer")
        r.setValue("Mozilla/5.0 RTRMonitor", forHTTPHeaderField: "User-Agent")
        if let form {
            r.httpMethod = "POST"
            r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            r.httpBody = form.map { "\(enc($0.0))=\(enc($0.1))" }.joined(separator: "&").data(using: .utf8)
        }
        let (data, resp) = try await session.data(for: r)
        guard let h = resp as? HTTPURLResponse else { throw RouterError.http(0) }
        if let sc = h.value(forHTTPHeaderField: "Set-Cookie") {
            for g in RX.matches(#"Cookie=([^;,]+)"#, sc) where g[1].contains("sid=") {
                cookie = "Cookie=" + g[1]
            }
        }
        if h.statusCode == 404 { throw RouterError.notFound }
        if h.statusCode >= 400 { throw RouterError.http(h.statusCode) }
        var s = String(decoding: data, as: UTF8.self)
        if s.hasPrefix("\u{feff}") { s.removeFirst() }
        return s
    }

    private func enc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    private func encodedPassword() -> String {
        switch pwMode {
        case "plain":
            return password
        case "sha256b64":
            let hex = SHA256.hash(data: Data(password.utf8)).map { String(format: "%02x", $0) }.joined()
            return Data(hex.utf8).base64EncodedString()
        default:
            return Data(password.utf8).base64EncodedString()
        }
    }

    func login() async throws {
        cookie = "Cookie=body:Language:english:id=-1"
        loggedIn = false
        _ = try? await request("/")
        let token = try await request("/asp/GetRandCount.asp", form: []).trimmed
        let resp = try await request("/login.cgi", form: [
            ("UserName", user),
            ("PassWord", encodedPassword()),
            ("Language", "english"),
            ("x.X_HW_Token", token),
        ])
        guard cookie.contains("sid=") else {
            if RX.test("locked|too many|try again", resp) {
                throw RouterError.login("Router dočasne zablokoval prihlásenie, skús o minútu.")
            }
            throw RouterError.login("Prihlásenie zlyhalo – skontroluj meno, heslo a kódovanie hesla v Nastaveniach.")
        }
        loggedIn = true
    }

    static func isLoginPage(_ t: String) -> Bool {
        RX.test("GetRandCount|login\\.cgi|loginbutton|txt_Username", t)
    }

    func get(_ path: String) async throws -> String {
        if !loggedIn { try await login() }
        var t = try await request(path)
        if Self.isLoginPage(t) {
            try await login()
            t = try await request(path)
            if Self.isLoginPage(t) {
                throw RouterError.login("Router odmietol reláciu – možno je admin prihlásený v prehliadači.")
            }
        }
        return t
    }

    func fetch(_ path: String) async throws -> PageResult {
        let t = try await get(path)
        return PageResult(path: path, text: t, parsed: JSParser.parse(t))
    }

    /// Quick reachability check without logging in.
    func ping() async -> Bool {
        do { _ = try await request("/"); return true } catch RouterError.notFound { return true } catch RouterError.http { return true } catch { return false }
    }
}

enum Pages {
    static let fast = [
        "/html/amp/ethinfo/ethinfo.asp",
        "/html/amp/wlaninfo/wlaninfo.asp",
        "/html/bbsp/common/wan_list_info.asp",
        "/html/bbsp/common/wan_list.asp",
    ]
    static let slow = [
        "/html/bbsp/waninfo/waninfo.asp",
        "/html/bbsp/userdevinfo/userdevinfo.asp",
        "/html/bbsp/common/GetLanUserDevInfo.asp",
        "/html/bbsp/dhcpinfo/dhcpinfo.asp",
        "/html/bbsp/common/GetLanUserDhcpInfo.asp",
        "/html/amp/opticinfo/opticinfo.asp",
        "/html/ssmp/deviceinfo/deviceinfo.asp",
    ]
}
