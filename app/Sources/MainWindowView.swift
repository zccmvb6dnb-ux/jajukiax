import Charts
import ServiceManagement
import SwiftUI

struct MainWindowView: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        NavigationSplitView {
            List(Tab.allCases, selection: Binding<Tab?>(get: { m.selectedTab }, set: { if let t = $0 { m.selectedTab = t } })) { t in
                Label(t.title, systemImage: t.icon)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(m.modelName) · \(m.settings.host)")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    Divider()
                    Text("© 2026 LUKY.EU").font(.caption2).foregroundStyle(.secondary)
                }
                .padding(12)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        } detail: {
            detail
                .navigationTitle(m.selectedTab.title)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        HStack(spacing: 6) {
                            ReachDot(reach: m.reach)
                            Text(m.reach == .online ? "Online" : (m.reach == .offline ? "Nedostupný" : "…"))
                                .font(.caption)
                            Text("· obnova \(m.settings.interval) s").font(.caption).foregroundStyle(.secondary)
                        }
                        Button {
                            m.openAdmin()
                        } label: {
                            Label("Admin rozhranie", systemImage: "arrow.up.right.square")
                        }
                        .help("Otvorí webové rozhranie routra v prehliadači")
                    }
                }
        }
        .frame(minWidth: 900, minHeight: 600)
    }

    @ViewBuilder private var detail: some View {
        switch m.selectedTab {
        case .overview: ScrollView { OverviewView().padding(20) }
        case .devices: DevicesView()
        case .interfaces: ScrollView { InterfacesView().padding(20) }
        case .optics: ScrollView { OpticsView().padding(20) }
        case .settings: ScrollView { SettingsView().padding(20) }
        }
    }
}

// MARK: - Overview

struct OverviewView: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let e = m.error { ErrorBanner(text: e) }
            HStack(spacing: 12) {
                SpeedCard(title: "↓ Download teraz", bps: m.down, color: Theme.down, big: 28)
                SpeedCard(title: "↑ Upload teraz", bps: m.up, color: Theme.up, big: 28)
                SpeedCard(title: "Špička (posledných 30 min)", bps: m.peak, color: .primary, big: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pripojené zariadenia").font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(m.onlineDevices.count)").font(.system(size: 28, weight: .semibold))
                        Text(m.deviceSummary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if let ip = m.thisMacIP {
                        Text("Tento Mac: \(ip)").font(.caption).foregroundStyle(Theme.down).monospacedDigit().textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .card()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    Text("Prenos (\(m.basis))").font(.headline)
                    Label("download", systemImage: "circle.fill").foregroundStyle(Theme.down).font(.caption)
                    Label("upload", systemImage: "circle.fill").foregroundStyle(Theme.up).font(.caption)
                    Spacer()
                }
                SpeedChart(samples: m.history)
                    .frame(height: 190)
            }
            .padding(14)
            .card()
            HStack(alignment: .top, spacing: 12) {
                InterfaceTable(interfaces: m.snapshot.interfaces)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .card()
                EventsList(events: Array(m.events.prefix(8)))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .card()
            }
        }
    }
}

struct ErrorBanner: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(Theme.bad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.bad.opacity(0.1)))
    }
}

struct SpeedChart: View {
    let samples: [Sample]
    var body: some View {
        if samples.count < 2 {
            Text("Graf sa zobrazí po pár meraniach…")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Chart {
                ForEach(samples) { s in
                    LineMark(x: .value("Čas", s.date), y: .value("Mb/s", s.down / 1_000_000), series: .value("Smer", "down"))
                        .foregroundStyle(Theme.down)
                    LineMark(x: .value("Čas", s.date), y: .value("Mb/s", s.up / 1_000_000), series: .value("Smer", "up"))
                        .foregroundStyle(Theme.up)
                }
            }
            .chartYAxisLabel("Mb/s")
        }
    }
}

struct InterfaceTable: View {
    let interfaces: [Iface]
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 7) {
            GridRow {
                Text("ROZHRANIE"); Text("LINKA"); Text("↓"); Text("↑")
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            Divider()
            if interfaces.isEmpty {
                Text("Zatiaľ žiadne údaje").foregroundStyle(.secondary)
            }
            ForEach(interfaces) { i in
                GridRow {
                    HStack(spacing: 6) {
                        StatusDot(ok: i.isDown ? false : (i.isUp ? true : nil))
                        Text(i.name)
                    }
                    Text(i.isWifi ? (i.ssid ?? i.linkText) : i.linkText).foregroundStyle(.secondary)
                    Text(Fmt.rate(i.downBps)).monospacedDigit()
                    Text(Fmt.rate(i.upBps)).monospacedDigit()
                }
            }
        }
    }
}

struct EventsList: View {
    let events: [RouterEvent]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Udalosti").font(.headline).padding(.bottom, 6)
            if events.isEmpty {
                Text("Zatiaľ nič").foregroundStyle(.secondary)
            }
            ForEach(events) { e in
                HStack(alignment: .top, spacing: 10) {
                    Text(Fmt.time.string(from: e.date)).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
                    Text(e.text).foregroundStyle(e.kind == .offline || e.kind == .warning ? Theme.bad : .primary)
                }
                .padding(.vertical, 5)
                Divider()
            }
        }
    }
}

// MARK: - Devices

struct DevicesView: View {
    @EnvironmentObject var m: Monitor
    @State private var query = ""

    private var rows: [Device] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty else { return m.snapshot.devices }
        return m.snapshot.devices.filter {
            $0.displayName.lowercased().contains(q) || $0.ip.contains(q) || $0.mac.contains(q) || ($0.port ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TextField("Hľadať názov, IP alebo MAC", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 280)
                let on = m.snapshot.devices.filter(\.isOnline).count
                Text("\(on) online · \(m.snapshot.devices.count - on) offline")
                    .foregroundStyle(.secondary)
                Spacer()
                if let ip = m.thisMacIP { ThisMacIP(ip: ip) }
            }
            Table(rows) {
                TableColumn("Zariadenie") { d in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(d.displayName).fontWeight(.medium)
                            if d.isThisMac { ThisMacBadge() }
                        }
                        if let t = d.type, !t.isEmpty { Text(t).font(.caption2).foregroundStyle(.secondary) }
                    }
                }
                TableColumn("IP adresa") { d in
                    Text(d.ip).monospacedDigit()
                        .fontWeight(d.isThisMac ? .semibold : .regular)
                        .foregroundStyle(d.isThisMac ? Theme.down : .primary)
                        .textSelection(.enabled)
                }
                TableColumn("MAC") { d in Text(d.mac).font(.system(size: 12, design: .monospaced)) }
                TableColumn("Pripojenie") { d in Text(d.port ?? "–") }
                TableColumn("Stav") { d in
                    Text(d.isOnline ? "online" : "offline")
                        .font(.caption)
                        .padding(.horizontal, 7).padding(.vertical, 1)
                        .background(Capsule().fill(d.isOnline ? Theme.ok.opacity(0.15) : Color.secondary.opacity(0.15)))
                        .foregroundStyle(d.isOnline ? Theme.ok : .secondary)
                }
                TableColumn("DHCP lease") { d in Text(d.lease ?? "–").foregroundStyle(.secondary) }
                TableColumn("Online") { d in Text(d.online ?? "–").foregroundStyle(.secondary) }
            }
            Text("Router neposkytuje prenos po jednotlivých zariadeniach, rýchlosť je vidieť po portoch a Wi‑Fi pásmach.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
    }
}

struct ThisMacIP: View {
    let ip: String
    @State private var copied = false
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "laptopcomputer").foregroundStyle(Theme.down)
            Text("Tento Mac:").foregroundStyle(.secondary)
            Text(ip).fontWeight(.semibold).monospacedDigit().textSelection(.enabled)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(ip, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Skopírovať IP adresu")
        }
    }
}

// MARK: - Interfaces

struct KeyValueList: View {
    let fields: [Field]
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 5) {
            ForEach(Array(fields.enumerated()), id: \.offset) { _, f in
                GridRow {
                    Text(f.key).foregroundStyle(.secondary)
                    Text(f.value).textSelection(.enabled)
                }
            }
        }
    }
}

struct InterfacesView: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if m.snapshot.interfaces.isEmpty {
                Text("Zatiaľ žiadne údaje o rozhraniach.").foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(m.snapshot.interfaces) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            StatusDot(ok: i.isDown ? false : (i.isUp ? true : nil), size: 8)
                            Text(i.name).font(.system(size: 14, weight: .semibold))
                        }
                        Text(i.isWifi ? (i.ssid ?? i.linkText) : i.linkText).foregroundStyle(.secondary)
                        Text("↓ \(Fmt.rate(i.downBps)) · ↑ \(Fmt.rate(i.upBps))").monospacedDigit()
                        Text("prenesené \(Fmt.bytes((i.rxBytes ?? 0) + (i.txBytes ?? 0)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .card()
                }
            }
            ForEach(m.snapshot.wan) { w in
                VStack(alignment: .leading, spacing: 8) {
                    Text("WAN pripojenie · \(w.name)").font(.headline)
                    KeyValueList(fields: w.fields)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .card()
            }
        }
    }
}

// MARK: - Optics & system

struct OpticsView: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let rx = m.opticalRx {
                let ok = rx > -27 && rx < -8
                VStack(alignment: .leading, spacing: 6) {
                    Text("Prijímaný optický výkon (Rx)").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.1f dBm", rx).replacingOccurrences(of: ".", with: ","))
                        .font(.system(size: 30, weight: .semibold)).monospacedDigit()
                    Text(ok ? "V norme (−8 až −27 dBm)" : "Mimo bežného rozsahu (−8 až −27 dBm)")
                        .font(.caption).foregroundStyle(ok ? Theme.ok : Theme.bad)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .card()
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Optický modul").font(.headline)
                    if m.snapshot.optical.isEmpty { Text("Žiadne údaje").foregroundStyle(.secondary) }
                    KeyValueList(fields: m.snapshot.optical)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(14)
                .card()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Systém").font(.headline)
                    if m.snapshot.system.isEmpty { Text("Žiadne údaje").foregroundStyle(.secondary) }
                    KeyValueList(fields: m.snapshot.system)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(14)
                .card()
            }
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var m: Monitor
    @State private var s = AppSettings.load()
    @State private var password = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var saved = false
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Form {
                Section("Pripojenie k routru") {
                    TextField("Adresa routra", text: $s.host)
                    TextField("Používateľ", text: $s.user)
                    SecureField("Heslo", text: $password, prompt: Text(m.hasPassword ? "uložené v Kľúčenke" : "heslo admina"))
                    Picker("Kódovanie hesla", selection: $s.pwMode) {
                        Text("Base64 (väčšina firmvérov)").tag("b64")
                        Text("SHA256 + Base64").tag("sha256b64")
                        Text("Bez kódovania").tag("plain")
                    }
                }
                Section("Zobrazenie") {
                    Picker("Interval obnovy", selection: $s.interval) {
                        ForEach([2, 5, 10, 30], id: \.self) { Text("\($0) s").tag($0) }
                    }
                    Picker("V lište zobraziť", selection: $s.barMode) {
                        Text("Ikonu so stavovou bodkou").tag(0)
                        Text("Ikonu + ↓ rýchlosť").tag(1)
                        Text("Ikonu + ↓ a ↑ rýchlosť").tag(2)
                    }
                    Toggle("Spustiť po prihlásení do Macu", isOn: $launchAtLogin)
                    if let e = loginError { Text(e).font(.caption).foregroundStyle(Theme.bad) }
                }
                Section("Upozornenia") {
                    Toggle("Nové zariadenie v sieti", isOn: $s.notifyNewDevice)
                    Toggle("Router nedostupný / opäť dostupný", isOn: $s.notifyOffline)
                    Toggle("Slabý optický signál (pod −27 dBm)", isOn: $s.notifyWeakSignal)
                }
                Section("Rozšírené") {
                    TextField("Ďalšie stránky routra", text: $s.extraPaths, prompt: Text("/html/... oddelené čiarkou"))
                    Button("Exportovať diagnostiku…") { m.exportDiagnostics() }
                    Text("Diagnostika uloží surové stránky routra do súboru – pomôže doladiť čítanie dát pre iný firmvér. Obsahuje MAC a IP adresy tvojej siete.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Button("Uložiť a pripojiť") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                if saved { Text("Uložené").foregroundStyle(Theme.ok) }
                Spacer()
            }
            .padding(.horizontal, 20)
            if !m.pageStatus.isEmpty {
                DisclosureGroup("Stav načítania stránok routra") {
                    KeyValueList(fields: m.pageStatus.keys.sorted().map { Field(key: $0, value: m.pageStatus[$0] ?? "") })
                        .font(.system(size: 11, design: .monospaced))
                        .padding(.top, 6)
                }
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .onAppear { s = m.settings }
    }

    private func save() {
        m.apply(s, password: password.isEmpty ? nil : password)
        password = ""
        loginError = nil
        do {
            if launchAtLogin, SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            } else if !launchAtLogin, SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginError = "Spustenie po prihlásení sa nepodarilo nastaviť: \(error.localizedDescription). Presuň apku do priečinka Aplikácie."
        }
        saved = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { saved = false }
    }
}
