import Foundation

// MARK: - Regex helper

enum RX {
    private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    static func re(_ pattern: String) -> NSRegularExpression {
        lock.lock(); defer { lock.unlock() }
        if let r = cache[pattern] { return r }
        let r = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        cache[pattern] = r
        return r
    }

    static func test(_ pattern: String, _ s: String) -> Bool {
        let ns = s as NSString
        return re(pattern).firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) != nil
    }

    /// All matches, each as [whole, group1, group2, ...]
    static func matches(_ pattern: String, _ s: String) -> [[String]] {
        let ns = s as NSString
        return re(pattern).matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    static func group(_ pattern: String, _ s: String) -> String? {
        guard let m = matches(pattern, s).first, m.count > 1 else { return nil }
        return m[1]
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Model

struct Field: Hashable {
    let key: String
    let value: String
}

struct JSObj {
    let type: String
    let page: String
    var fields: [Field]

    func key(_ pattern: String, exclude: String? = nil) -> String? {
        for f in fields {
            let k = f.key.lowercased()
            if RX.test(pattern, k) {
                if let ex = exclude, RX.test(ex, k) { continue }
                return f.key
            }
        }
        return nil
    }

    func val(_ pattern: String, exclude: String? = nil) -> String? {
        guard let k = key(pattern, exclude: exclude) else { return nil }
        return fields.first(where: { $0.key == k })?.value
    }
}

struct Iface: Identifiable {
    var id: String { name }
    var name: String
    var ssid: String?
    var status: String?
    var speed: String?
    var duplex: String?
    var rxBytes: Int64?
    var txBytes: Int64?
    var rxBps: Double?
    var txBps: Double?

    var isWAN: Bool { name.hasPrefix("WAN") }
    var isWifi: Bool { name.hasPrefix("Wi") }

    /// Download = towards the user. On WAN it is received data, on LAN/Wi-Fi it is data the router sends to clients.
    var downBps: Double? { isWAN ? rxBps : txBps }
    var upBps: Double? { isWAN ? txBps : rxBps }

    var isDown: Bool {
        guard let s = status?.lowercased() else { return false }
        return RX.test("down|nolink|no link|disconn|^0$|disabled|error", s)
    }
    var isUp: Bool {
        if let s = status?.lowercased() { return RX.test("^(up|connected|1|enable|enabled|ok|active)$", s) }
        return (speed ?? "").isEmpty == false || rxBytes != nil
    }

    var linkText: String {
        if isDown { return "bez linky" }
        var parts: [String] = []
        if let sp = speed, !sp.isEmpty {
            if let n = Int(sp) { parts.append(n >= 1000 ? "\(n / 1000) Gb/s" : "\(n) Mb/s") } else { parts.append(sp) }
        }
        if let d = duplex, !d.isEmpty { parts.append(d.capitalized) }
        if parts.isEmpty, let s = status { parts.append(s) }
        return parts.joined(separator: " · ")
    }
}

struct Device: Identifiable {
    var id: String { mac }
    var mac: String
    var ip: String = ""
    var name: String?
    var port: String?
    var status: String?
    var lease: String?
    var type: String?
    var online: String?
    var sources: Set<String> = []
    var isThisMac = false

    var displayName: String { (name?.isEmpty == false ? name : nil) ?? "Neznáme zariadenie" }
    var isOnline: Bool {
        guard let s = status?.lowercased(), !s.isEmpty else { return true }
        return !RX.test("offline|down|^0$|inactive|disconn", s)
    }
    var ipSortKey: [Int] { ip.split(separator: ".").map { Int($0) ?? 0 } }
}

struct WanConn: Identifiable {
    var id: String { name }
    var name: String
    var fields: [Field]
}

struct Snapshot {
    var interfaces: [Iface] = []
    var devices: [Device] = []
    var wan: [WanConn] = []
    var optical: [Field] = []
    var system: [Field] = []
}

// MARK: - JavaScript data parser

enum JSParser {
    struct Result {
        var funcs: [String: [String]] = [:]
        var ctors: [(String, [String])] = []
        var scalars: [(String, String)] = []
    }

    static let skip: Set<String> = ["Array", "Date", "RegExp", "Object", "Image", "Option", "Function", "Error",
                                    "XMLHttpRequest", "ActiveXObject", "String", "Number", "Boolean"]

    static func parse(_ text: String) -> Result {
        var res = Result()
        for g in RX.matches(#"\bfunction\s+([A-Za-z_]\w*)\s*\(([^)]*)\)"#, text) {
            res.funcs[g[1]] = g[2].split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
        }
        let u = Array(text.utf16)
        let ns = text as NSString
        for m in RX.re(#"\bnew\s+([A-Za-z_]\w*)\s*\("#).matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: m.range(at: 1))
            if skip.contains(name) { continue }
            var args = parseArgs(u, start: m.range.location + m.range.length)
            while let last = args.last, last == "null" { args.removeLast() }
            if !args.isEmpty { res.ctors.append((name, args)) }
        }
        let scalarPattern = #"\bvar\s+([A-Za-z_]\w*)\s*=\s*('(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?)\s*;"#
        for g in RX.matches(scalarPattern, text) {
            var v = g[2]
            if v.hasPrefix("'") || v.hasPrefix("\"") { v = unescape(String(v.dropFirst().dropLast())) }
            res.scalars.append((g[1], v))
        }
        return res
    }

    static func parseArgs(_ u: [UInt16], start: Int) -> [String] {
        let SQ: UInt16 = 39, DQ: UInt16 = 34, BS: UInt16 = 92, COMMA: UInt16 = 44
        let opens: Set<UInt16> = [40, 91, 123], closes: Set<UInt16> = [41, 93, 125]
        var args: [String] = []
        var cur: [UInt16] = []
        var isStr = false
        var depth = 0
        var i = start
        let n = u.count
        func flush() {
            let s = String(decoding: cur, as: UTF16.self)
            args.append(isStr ? s : s.trimmed)
            cur = []; isStr = false
        }
        while i < n {
            let ch = u[i]
            if ch == SQ || ch == DQ {
                var j = i + 1
                var buf: [UInt16] = []
                while j < n && u[j] != ch {
                    if u[j] == BS && j + 1 < n { buf.append(u[j]); buf.append(u[j + 1]); j += 2 } else { buf.append(u[j]); j += 1 }
                }
                if !isStr { cur = [] }
                cur.append(contentsOf: Array(unescape(String(decoding: buf, as: UTF16.self)).utf16))
                isStr = true
                i = j + 1
                continue
            }
            if opens.contains(ch) {
                depth += 1
            } else if closes.contains(ch) {
                if depth == 0 {
                    if isStr || !String(decoding: cur, as: UTF16.self).trimmed.isEmpty { flush() }
                    return args
                }
                depth -= 1
            } else if ch == COMMA && depth == 0 {
                flush(); i += 1; continue
            }
            if !isStr { cur.append(ch) }
            i += 1
        }
        return args
    }

    static func unescape(_ s: String) -> String {
        guard s.contains("\\") else { return s }
        let u = Array(s.utf16)
        var out: [UInt16] = []
        var i = 0
        while i < u.count {
            if u[i] == 92, i + 1 < u.count {
                let c = u[i + 1]
                if c == 120, i + 3 < u.count, let v = UInt16(String(decoding: u[(i + 2)...(i + 3)], as: UTF16.self), radix: 16) {
                    out.append(v); i += 4; continue
                }
                if c == 117, i + 5 < u.count, let v = UInt16(String(decoding: u[(i + 2)...(i + 5)], as: UTF16.self), radix: 16) {
                    out.append(v); i += 6; continue
                }
                switch c {
                case 110: out.append(10)
                case 116: out.append(9)
                case 114: out.append(13)
                default: out.append(c)
                }
                i += 2
                continue
            }
            out.append(u[i]); i += 1
        }
        return String(decoding: out, as: UTF16.self)
    }
}

// MARK: - Turning parsed objects into a snapshot

enum Builder {
    static let macRe = #"^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$"#
    static let ipRe = #"^\d{1,3}(\.\d{1,3}){3}$"#
    static let txPat = "bytes?_?sent|sentbytes|txbytes|bytes?tx|sendbytes|bytessend|totalbytessent"
    static let rxPat = "bytes?_?rec|receivedbytes|rxbytes|bytes?rx|recvbytes|totalbytesreceived"
    static let systemKeys = "cpu|mem|uptime|temper|softwarever|hardwarever|serial|devicetype|productname|modelname"

    static func name(fields args: [String], type: String, sigs: [String: [String]]) -> [Field] {
        let sig = sigs[type] ?? []
        return args.enumerated().map { e in Field(key: e.offset < sig.count ? sig[e.offset] : "arg\(e.offset)", value: e.element) }
    }

    static func build(_ objs: [JSObj], scalars: [String: [(String, String)]]) -> Snapshot {
        var snap = Snapshot()
        var ifaces: [String: Iface] = [:]
        var order: [String] = []
        var devs: [String: Device] = [:]
        var wans: [String: WanConn] = [:]
        var wanOrder: [String] = []

        for o in objs {
            let page = o.page.lowercased()
            let type = o.type.lowercased()
            let domKey = o.key("domain|^path$|instance")
            let dom = domKey.flatMap { k in o.fields.first(where: { $0.key == k })?.value } ?? ""
            let macField = o.fields.first { RX.test(macRe, $0.value.trimmed) }
            let ipField = o.fields.first { f in
                let k = f.key.lowercased()
                return RX.test(ipRe, f.value.trimmed) && !k.contains("mask") && !k.contains("gate") && !k.contains("dns")
            }

            // Connected devices (DHCP list, LAN user device list)
            if let mf = macField, let ipf = ipField,
               page.contains("userdev") || page.contains("dhcp") || type.contains("dev") || type.contains("dhcp") {
                let mac = mf.value.trimmed.lowercased().replacingOccurrences(of: "-", with: ":")
                var d = devs[mac] ?? Device(mac: mac)
                d.ip = ipf.value.trimmed
                if d.name == nil, let v = o.val("hostname|devname|^name$|host", exclude: "domain|alias"), !v.isEmpty, v != "--" { d.name = v }
                if let v = o.val("alias"), !v.trimmed.isEmpty { d.name = v }
                if d.port == nil, let v = o.val("^port$|porttype|interface|^port", exclude: "num"), !v.isEmpty { d.port = v }
                if let v = o.val("devstatus|status|online", exclude: "time"), !v.isEmpty { d.status = v }
                if let v = o.val("remain|lease|expire"), !v.isEmpty { d.lease = v }
                if d.type == nil, let v = o.val("devtype|devicetype|ostype", exclude: "user"), !v.isEmpty { d.type = v }
                if let v = o.val("onlinetime|^time$|accesstime|connecttime"), !v.isEmpty { d.online = v }
                d.sources.insert((page + type).contains("dhcp") ? "DHCP" : "LAN")
                devs[mac] = d
                continue
            }

            let cleanFields = o.fields.filter { !$0.value.trimmed.isEmpty && $0.key != domKey }

            if page.contains("optic") || type.contains("optic") {
                snap.optical.append(contentsOf: cleanFields)
                continue
            }
            if page.contains("deviceinfo") {
                snap.system.append(contentsOf: cleanFields)
                continue
            }

            if RX.test(#"WAN(IP|PPP)Connection"#, dom) || (type.hasPrefix("wan") && ipField != nil) {
                let n = shortName(dom, o)
                if let existing = wans[n] {
                    if cleanFields.count > existing.fields.count { wans[n] = WanConn(name: n, fields: cleanFields) }
                } else {
                    wans[n] = WanConn(name: n, fields: cleanFields); wanOrder.append(n)
                }
            }

            let tx = o.val(txPat), rx = o.val(rxPat)
            let st = o.val("^status$|linkstatus|portstatus|^state$")
            let sp = o.val("speed|bitrate|maxbitrate")
            let dp = o.val("duplex|^mode$")
            if !dom.isEmpty, tx != nil || rx != nil || st != nil || sp != nil, RX.test("Ethernet|WLAN|WAN", dom) {
                let n = shortName(dom, o)
                if ifaces[n] == nil { ifaces[n] = Iface(name: n); order.append(n) }
                var it = ifaces[n]!
                if let v = tx, let x = Int64(v.trimmed) { it.txBytes = x }
                if let v = rx, let x = Int64(v.trimmed) { it.rxBytes = x }
                if let v = st, !v.isEmpty { it.status = v }
                if let v = sp, !v.isEmpty { it.speed = v }
                if let v = dp, !v.isEmpty { it.duplex = v }
                if let s = o.val("^ssid$|essid"), !s.isEmpty { it.ssid = s }
                ifaces[n] = it
            }
        }

        for (_, list) in scalars {
            for (k, v) in list where RX.test(systemKeys, k) && !v.isEmpty {
                snap.system.append(Field(key: k, value: v))
            }
        }

        snap.interfaces = order.compactMap { ifaces[$0] }.sorted { rank($0.name) < rank($1.name) }
        snap.devices = devs.values.sorted { a, b in
            if a.isOnline != b.isOnline { return a.isOnline }
            return a.ipSortKey.lexicographicallyPrecedes(b.ipSortKey)
        }
        snap.wan = wanOrder.compactMap { wans[$0] }
        return snap
    }

    static func rank(_ n: String) -> String {
        if n.hasPrefix("WAN") { return "0" + n }
        if n.hasPrefix("LAN") { return "1" + n }
        return "2" + n
    }

    static func shortName(_ d: String, _ o: JSObj) -> String {
        if let n = RX.group(#"LANEthernetInterfaceConfig\.(\d+)"#, d) { return "LAN\(n)" }
        if let n = RX.group(#"WLANConfiguration\.(\d+)"#, d) {
            switch Int(n) ?? 0 {
            case 1: return "Wi‑Fi 2,4 GHz"
            case 5: return "Wi‑Fi 5 GHz"
            default: return "Wi‑Fi \(n)"
            }
        }
        if let n = RX.group(#"WANConnectionDevice\.(\d+)"#, d) { return n == "1" ? "WAN" : "WAN\(n)" }
        if d.contains("WAN") { return "WAN" }
        let parts = d.split(separator: ".")
        return parts.count > 2 ? String(parts[parts.count - 2]) : (d.isEmpty ? "?" : d)
    }
}
