import AppKit
import Foundation
import UniformTypeIdentifiers
import UserNotifications

enum Reach { case unknown, online, offline }

enum Tab: String, CaseIterable, Identifiable {
    case overview, devices, interfaces, optics, settings
    var id: Tab { self }
    var title: String {
        switch self {
        case .overview: return "Prehľad"
        case .devices: return "Zariadenia"
        case .interfaces: return "Rozhrania"
        case .optics: return "Optika a systém"
        case .settings: return "Nastavenia"
        }
    }
    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .devices: return "laptopcomputer.and.iphone"
        case .interfaces: return "cable.connector"
        case .optics: return "lightbulb.led"
        case .settings: return "gearshape"
        }
    }
}

struct Sample: Identifiable {
    let id = UUID()
    let date: Date
    let down: Double
    let up: Double
}

struct RouterEvent: Identifiable {
    enum Kind { case joined, left, online, offline, info, warning }
    let id = UUID()
    let date: Date
    let kind: Kind
    let text: String
}

struct Tile: Identifiable {
    let id: String
    let name: String
    let ok: Bool?
    let info: String
}

@MainActor
final class Monitor: ObservableObject {
    @Published var settings = AppSettings.load()
    @Published var reach: Reach = .unknown
    @Published var snapshot = Snapshot()
    @Published var down: Double?
    @Published var up: Double?
    @Published var basis = ""
    @Published var history: [Sample] = []
    @Published var events: [RouterEvent] = []
    @Published var lastUpdate: Date?
    @Published var error: String?
    @Published var selectedTab: Tab = .overview
    @Published var pageStatus: [String: String] = [:]
    @Published private(set) var hasPassword = false
    /// IP of the Mac this app runs on (as the router sees it, else from the Mac's own interfaces).
    @Published var thisMacIP: String?

    private var password: String?
    private var client: RouterClient?
    private var sigs: [String: [String]] = [:]
    private var rawPages: [String: String] = [:]
    private var scalars: [String: [(String, String)]] = [:]
    private var slowObjs: [RawObj] = []
    private var prev: [String: (date: Date, rx: Int64?, tx: Int64?)] = [:]
    private var knownMacs: Set<String>?
    private var tick = 0
    private var loop: Task<Void, Never>?
    private var backoffUntil = Date.distantPast
    private var weakNotified = false

    var isConfigured: Bool { !settings.user.isEmpty && password != nil }

    init() {
        password = Keychain.password(for: settings.user)
        hasPassword = password != nil
    }

    // MARK: lifecycle

    func start() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        restart()
    }

    func restart() {
        loop?.cancel()
        client = nil
        tick = 0
        prev.removeAll()
        backoffUntil = .distantPast
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.pollOnce()
                let secs = max(2, self?.settings.interval ?? 5)
                try? await Task.sleep(nanoseconds: UInt64(secs) * 1_000_000_000)
            }
        }
    }

    func apply(_ s: AppSettings, password newPassword: String?) {
        let userChanged = s.user != settings.user
        settings = s
        s.save()
        if let p = newPassword, !p.isEmpty {
            Keychain.set(p, for: s.user)
            password = p
        } else if userChanged {
            password = Keychain.password(for: s.user)
        }
        hasPassword = password != nil
        error = nil
        restart()
    }

    // MARK: polling

    private func pollOnce() async {
        guard Date() >= backoffUntil else { return }
        guard isConfigured, let pw = password else {
            error = "Zadaj prihlasovacie údaje routra v Nastaveniach."
            let c = RouterClient(host: settings.host, user: "", password: "", pwMode: "b64")
            setReach(await c.ping() ? .online : .offline)
            return
        }
        if client == nil {
            client = RouterClient(host: settings.host, user: settings.user, password: pw, pwMode: settings.pwMode)
        }
        guard let client else { return }
        let slow = tick % 6 == 0
        do {
            let fastObjs = try await fetch(client, Pages.fast + settings.extraPathList)
            if slow { slowObjs = try await fetch(client, Pages.slow) }
            tick += 1
            process(fastObjs + slowObjs, devicesFresh: slow)
            error = nil
            setReach(.online)
        } catch let RouterError.login(msg) {
            self.client = nil
            backoffUntil = Date().addingTimeInterval(65)
            error = msg
            setReach(await client.ping() ? .online : .offline)
        } catch {
            self.client = nil
            self.error = "Router nie je dostupný (\(error.localizedDescription))."
            setReach(.offline)
        }
    }

    private func fetch(_ client: RouterClient, _ paths: [String]) async throws -> [RawObj] {
        var out: [RawObj] = []
        for p in paths {
            do {
                let r = try await client.fetch(p)
                rawPages[p] = r.text
                sigs.merge(r.parsed.funcs) { _, new in new }
                scalars[p] = r.parsed.scalars
                pageStatus[p] = "ok (\(r.parsed.ctors.count) obj.)"
                out += r.parsed.ctors.map { RawObj(type: $0.0, page: p, args: $0.1) }
            } catch RouterError.notFound {
                pageStatus[p] = "neexistuje"
            } catch let RouterError.http(code) {
                pageStatus[p] = "HTTP \(code)"
            }
        }
        return out
    }

    private func process(_ raw: [RawObj], devicesFresh: Bool) {
        let objs = raw.map { JSObj(type: $0.type, page: $0.page, fields: Builder.name(fields: $0.args, type: $0.type, sigs: sigs)) }
        var snap = Builder.build(objs, scalars: scalars)
        markThisMac(&snap)
        let now = Date()

        var totalD = 0.0, totalU = 0.0, haveWan = false, any = false
        for i in snap.interfaces.indices {
            var it = snap.interfaces[i]
            guard it.rxBytes != nil || it.txBytes != nil else { continue }
            guard let p = prev[it.name] else {
                prev[it.name] = (now, it.rxBytes, it.txBytes)
                continue
            }
            if p.rx == it.rxBytes && p.tx == it.txBytes {
                it.rxBps = 0; it.txBps = 0          // nothing new: keep old timestamp for a correct average later
            } else {
                let dt = now.timeIntervalSince(p.date)
                if dt > 0 {
                    if let r = it.rxBytes, let pr = p.rx, r >= pr { it.rxBps = Double(r - pr) * 8 / dt }
                    if let t = it.txBytes, let pt = p.tx, t >= pt { it.txBps = Double(t - pt) * 8 / dt }
                }
                prev[it.name] = (now, it.rxBytes, it.txBytes)
            }
            snap.interfaces[i] = it
            if it.isWAN {
                if !haveWan { totalD = 0; totalU = 0 }
                haveWan = true
                totalD += it.rxBps ?? 0; totalU += it.txBps ?? 0; any = true
            } else if !haveWan {
                totalD += it.txBps ?? 0; totalU += it.rxBps ?? 0; any = true
            }
        }
        if any {
            down = totalD; up = totalU
            history.append(Sample(date: now, down: totalD, up: totalU))
            if history.count > 360 { history.removeFirst(history.count - 360) }
        }
        basis = haveWan ? "WAN" : "súčet LAN a Wi‑Fi"

        if devicesFresh { diffDevices(snap.devices) }
        checkOptics(snap.optical)
        snapshot = snap
        lastUpdate = now
    }

    private func markThisMac(_ snap: inout Snapshot) {
        let local = LocalHost.addresses()
        for i in snap.devices.indices {
            let d = snap.devices[i]
            if local.macs.contains(d.mac) || local.ips.contains(d.ip) { snap.devices[i].isThisMac = true }
        }
        snap.devices.sort { a, b in
            if a.isThisMac != b.isThisMac { return a.isThisMac }
            if a.isOnline != b.isOnline { return a.isOnline }
            return a.ipSortKey.lexicographicallyPrecedes(b.ipSortKey)
        }
        if let me = snap.devices.first(where: \.isThisMac) {
            thisMacIP = me.ip
        } else {
            // Not in the router's list (yet): pick our address in the router's subnet, if any.
            let prefix = settings.host.split(separator: ".").prefix(3).joined(separator: ".") + "."
            thisMacIP = local.ips.first(where: { $0.hasPrefix(prefix) }) ?? local.ips.sorted().first
        }
    }

    private func diffDevices(_ devices: [Device]) {
        let online = devices.filter(\.isOnline)
        let macs = Set(online.map(\.mac))
        if let known = knownMacs {
            for d in online where !known.contains(d.mac) {
                addEvent(.joined, "Nové zariadenie: \(d.displayName) (\(d.ip))")
                if settings.notifyNewDevice { notify("Nové zariadenie v sieti", "\(d.displayName) · \(d.ip)") }
            }
            for mac in known.subtracting(macs) {
                let name = devices.first(where: { $0.mac == mac })?.displayName ?? mac
                addEvent(.left, "Odpojené: \(name)")
            }
        } else if !online.isEmpty {
            addEvent(.info, "Pripojených zariadení: \(online.count)")
        }
        knownMacs = macs
    }

    static func opticalRx(_ fields: [Field]) -> Double? {
        for f in fields {
            let k = f.key.lowercased()
            if RX.test("rx|rev|receiv", k), RX.test("power|pwr|level", k) || k.hasPrefix("rx"),
               let v = Double(f.value.trimmed.replacingOccurrences(of: ",", with: ".")) {
                return v
            }
        }
        return nil
    }

    var opticalRx: Double? { Monitor.opticalRx(snapshot.optical) }

    private func checkOptics(_ fields: [Field]) {
        guard let rx = Monitor.opticalRx(fields) else { return }
        if rx < -27 && !weakNotified {
            weakNotified = true
            addEvent(.warning, "Slabý optický signál: \(rx) dBm")
            if settings.notifyWeakSignal { notify("Slabý optický signál", "Prijímaný výkon \(rx) dBm") }
        } else if rx > -26 {
            weakNotified = false
        }
    }

    private func setReach(_ r: Reach) {
        let old = reach
        reach = r
        guard old != r, old != .unknown else { return }
        if r == .offline {
            addEvent(.offline, "Router nedostupný")
            if settings.notifyOffline { notify("Router nedostupný", "\(settings.host) neodpovedá.") }
        } else if r == .online {
            addEvent(.online, "Router opäť dostupný")
            if settings.notifyOffline { notify("Router opäť dostupný", settings.host) }
        }
    }

    private func addEvent(_ k: RouterEvent.Kind, _ text: String) {
        events.insert(RouterEvent(date: Date(), kind: k, text: text), at: 0)
        if events.count > 100 { events.removeLast(events.count - 100) }
    }

    private func notify(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)) { _ in }
    }

    // MARK: derived values for views

    var onlineDevices: [Device] { snapshot.devices.filter(\.isOnline) }

    var deviceSummary: String {
        let on = onlineDevices
        let wifi = on.filter { RX.test("wi|wlan|ssid|ghz", $0.port ?? "") }.count
        return "\(on.count) · \(on.count - wifi) LAN, \(wifi) Wi‑Fi"
    }

    var lastJoin: RouterEvent? { events.first { $0.kind == .joined } }

    var tiles: [Tile] {
        var t = snapshot.interfaces.map { i -> Tile in
            let info: String
            if i.isWifi { info = i.ssid ?? (i.isDown ? "vypnuté" : "zapnuté") } else { info = i.linkText }
            return Tile(id: i.name, name: i.name.replacingOccurrences(of: "Wi‑Fi ", with: ""), ok: i.isDown ? false : (i.isUp ? true : nil), info: info)
        }
        if let rx = opticalRx {
            t.append(Tile(id: "optika", name: "Optika", ok: rx > -27 && rx < -8, info: String(format: "%.1f dBm", rx).replacingOccurrences(of: ".", with: ",")))
        }
        return t
    }

    var modelName: String {
        snapshot.system.first(where: { RX.test("modelname|productname|devicetype", $0.key) })?.value ?? "Router"
    }

    var peak: Double? { history.map(\.down).max() }

    func openAdmin() {
        var h = settings.host.trimmed
        if !h.hasPrefix("http") { h = "http://" + h }
        if let url = URL(string: h) { NSWorkspace.shared.open(url) }
    }

    func exportDiagnostics() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "rtrmonitor-diagnostika.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let payload: [String: Any] = [
            "host": settings.host,
            "pages": pageStatus,
            "raw": rawPages,
            "error": error ?? "",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url)
        }
    }
}
