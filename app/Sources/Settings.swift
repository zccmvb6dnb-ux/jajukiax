import Foundation
import Security

struct AppSettings: Equatable {
    var host = "192.168.100.1"
    var user = ""
    var pwMode = "b64"
    var interval = 5
    var barMode = 0          // 0 = len ikona, 1 = ikona + ↓, 2 = ikona + ↓ ↑
    var notifyNewDevice = true
    var notifyOffline = true
    var notifyWeakSignal = false
    var extraPaths = ""

    var extraPathList: [String] {
        extraPaths.split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == " " })
            .map { String($0).trimmed }
            .filter { $0.hasPrefix("/") }
    }

    private static let d = UserDefaults.standard

    static func load() -> AppSettings {
        var s = AppSettings()
        if let v = d.string(forKey: "host"), !v.isEmpty { s.host = v }
        s.user = d.string(forKey: "user") ?? ""
        s.pwMode = d.string(forKey: "pwMode") ?? "b64"
        if d.object(forKey: "interval") != nil { s.interval = max(2, d.integer(forKey: "interval")) }
        s.barMode = d.integer(forKey: "barMode")
        if d.object(forKey: "notifyNewDevice") != nil { s.notifyNewDevice = d.bool(forKey: "notifyNewDevice") }
        if d.object(forKey: "notifyOffline") != nil { s.notifyOffline = d.bool(forKey: "notifyOffline") }
        s.notifyWeakSignal = d.bool(forKey: "notifyWeakSignal")
        s.extraPaths = d.string(forKey: "extraPaths") ?? ""
        return s
    }

    func save() {
        let d = AppSettings.d
        d.set(host, forKey: "host")
        d.set(user, forKey: "user")
        d.set(pwMode, forKey: "pwMode")
        d.set(interval, forKey: "interval")
        d.set(barMode, forKey: "barMode")
        d.set(notifyNewDevice, forKey: "notifyNewDevice")
        d.set(notifyOffline, forKey: "notifyOffline")
        d.set(notifyWeakSignal, forKey: "notifyWeakSignal")
        d.set(extraPaths, forKey: "extraPaths")
    }
}

enum Keychain {
    static let service = "eu.luky.rtrmonitor"

    static func password(for account: String) -> String? {
        guard !account.isEmpty else { return nil }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ password: String, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(password.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

enum Fmt {
    /// Mb/s number with Slovak decimal comma, e.g. "12,3"
    static func mbps(_ bps: Double?) -> String {
        guard let b = bps else { return "–" }
        let v = b / 1_000_000
        let s = v >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v)
        return s.replacingOccurrences(of: ".", with: ",")
    }

    static func rate(_ bps: Double?) -> String {
        guard var v = bps else { return "–" }
        let units = ["b/s", "kb/s", "Mb/s", "Gb/s"]
        var i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        let s = (i == 0 || v >= 100) ? String(format: "%.0f", v) : String(format: "%.1f", v)
        return s.replacingOccurrences(of: ".", with: ",") + " " + units[i]
    }

    static func bytes(_ b: Int64?) -> String {
        guard let b else { return "–" }
        var v = Double(b)
        let units = ["B", "kB", "MB", "GB", "TB"]
        var i = 0
        while v >= 1024 && i < units.count - 1 { v /= 1024; i += 1 }
        return String(format: i == 0 ? "%.0f" : "%.1f", v).replacingOccurrences(of: ".", with: ",") + " " + units[i]
    }

    static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    static func ago(_ d: Date?) -> String {
        guard let d else { return "" }
        let s = Int(Date().timeIntervalSince(d))
        if s < 5 { return "práve teraz" }
        if s < 60 { return "pred \(s) s" }
        if s < 3600 { return "pred \(s / 60) min" }
        return "o " + time.string(from: d)
    }
}
