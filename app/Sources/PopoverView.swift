import SwiftUI

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .kerning(0.4)
    }
}

struct StatusDot: View {
    let ok: Bool?
    var size: CGFloat = 7
    var body: some View {
        Circle()
            .fill(ok == true ? Theme.ok : (ok == false ? Color(nsColor: .tertiaryLabelColor) : Color(nsColor: .systemGray)))
            .frame(width: size, height: size)
    }
}

struct ReachDot: View {
    let reach: Reach
    var body: some View {
        Circle()
            .fill(reach == .online ? Theme.ok : (reach == .offline ? Theme.bad : Color(nsColor: .systemGray)))
            .frame(width: 8, height: 8)
    }
}

struct ThisMacBadge: View {
    var body: some View {
        Label("Tento Mac", systemImage: "laptopcomputer")
            .font(.system(size: 10, weight: .semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().fill(Theme.down.opacity(0.15)))
            .foregroundStyle(Theme.down)
            .fixedSize()
            .help("Zariadenie, na ktorom beží RTR Monitor")
    }
}

struct SpeedCard: View {
    let title: String
    let bps: Double?
    let color: Color
    var big: CGFloat = 26
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Fmt.mbps(bps))
                    .font(.system(size: big, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                Text("Mb/s").font(.caption).foregroundStyle(color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .card()
    }
}

struct IfaceTile: View {
    let tile: Tile
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                StatusDot(ok: tile.ok, size: 6)
                Text(tile.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            }
            Text(tile.info).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .card()
    }
}

struct PopoverView: View {
    @EnvironmentObject var m: Monitor
    var openWindow: (Tab) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let e = m.error {
                Text(e)
                    .font(.caption)
                    .foregroundStyle(Theme.bad)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                SpeedCard(title: "↓ Download", bps: m.down, color: Theme.down)
                SpeedCard(title: "↑ Upload", bps: m.up, color: Theme.up)
            }
            if !m.tiles.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("Rozhrania")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(m.tiles) { IfaceTile(tile: $0) }
                    }
                }
            }
            devices
            Divider()
            HStack(spacing: 8) {
                Button("Otvoriť okno") { openWindow(.overview) }
                    .buttonStyle(.borderedProminent)
                Button {
                    m.openAdmin()
                } label: {
                    Label("Admin rozhranie", systemImage: "arrow.up.right.square")
                }
                Spacer()
                Button("Ukončiť") { NSApp.terminate(nil) }
            }
            .controlSize(.regular)
        }
        .padding(14)
        .frame(width: 380)
    }

    private var header: some View {
        HStack(spacing: 8) {
            ReachDot(reach: m.reach)
            Text(m.modelName).font(.system(size: 13, weight: .semibold))
            Text("\(m.settings.host) · \(m.reach == .online ? "online" : (m.reach == .offline ? "nedostupný" : "…"))")
                .font(.caption)
                .foregroundStyle(m.reach == .offline ? Theme.bad : .secondary)
            Spacer()
            Text(Fmt.ago(m.lastUpdate)).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var devices: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                SectionLabel("Pripojené zariadenia")
                Text(m.deviceSummary).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button("Všetky") { openWindow(.devices) }
                    .buttonStyle(.link)
                    .font(.caption)
            }
            VStack(spacing: 0) {
                if let ip = m.thisMacIP, !m.onlineDevices.contains(where: \.isThisMac) {
                    HStack(spacing: 8) {
                        ThisMacBadge()
                        Spacer(minLength: 6)
                        Text(ip).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.down).textSelection(.enabled)
                    }
                    .padding(.vertical, 5)
                    Divider()
                }
                if m.onlineDevices.isEmpty {
                    Text(m.isConfigured ? "Načítavam…" : "Najprv zadaj prihlásenie v Nastaveniach.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                }
                ForEach(Array(m.onlineDevices.prefix(8))) { d in
                    HStack(spacing: 8) {
                        StatusDot(ok: true, size: 6)
                        Text(d.displayName).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.tail)
                        if d.isThisMac { ThisMacBadge() }
                        Spacer(minLength: 6)
                        Text(d.ip).font(.system(size: 12, weight: d.isThisMac ? .semibold : .regular)).monospacedDigit()
                            .foregroundStyle(d.isThisMac ? Theme.down : .secondary)
                            .textSelection(.enabled)
                        Text(d.port ?? "").font(.system(size: 11)).foregroundStyle(.secondary)
                            .frame(width: 70, alignment: .trailing).lineLimit(1)
                    }
                    .padding(.vertical, 5)
                    Divider()
                }
                if m.onlineDevices.count > 8 {
                    Text("+ ďalších \(m.onlineDevices.count - 8)").font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
                }
                if let j = m.lastJoin {
                    Text("\(j.text) · \(Fmt.time.string(from: j.date))")
                        .font(.caption2).foregroundStyle(Theme.ok)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                }
            }
            .padding(.horizontal, 10)
            .card()
        }
    }
}
