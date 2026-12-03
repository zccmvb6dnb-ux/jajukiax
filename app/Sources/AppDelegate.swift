import AppKit
import Combine
import SwiftUI

enum Theme {
    static let down = Color(nsColor: .systemBlue)
    static let up = Color(nsColor: .systemOrange)
    static let ok = Color(nsColor: .systemGreen)
    static let bad = Color(nsColor: .systemRed)
}

enum StatusIcon {
    static func image(_ reach: Reach) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            let sym = (NSImage(systemSymbolName: "wifi.router", accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: "network", accessibilityDescription: nil))?
                .withSymbolConfiguration(cfg)
            if let sym {
                let s = sym.size
                let r = NSRect(x: 0, y: (rect.height - s.height) / 2, width: s.width, height: s.height)
                NSGraphicsContext.saveGraphicsState()
                sym.draw(in: r)
                NSColor.labelColor.set()
                r.fill(using: .sourceAtop)
                NSGraphicsContext.restoreGraphicsState()
            }
            let dot = NSRect(x: rect.width - 8, y: 1, width: 7, height: 7)
            let color: NSColor
            switch reach {
            case .online: color = .systemGreen
            case .offline: color = .systemRed
            case .unknown: color = .systemGray
            }
            color.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        img.isTemplate = false
        img.accessibilityDescription = reach == .online ? "Router online" : (reach == .offline ? "Router nedostupný" : "Router")
        return img
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var window: NSWindow?
    private var bag = Set<AnyCancellable>()
    private var lastReach: Reach?
    private var lastTitle = "?"

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.target = self
            b.action = #selector(togglePopover(_:))
            b.imagePosition = .imageLeading
            b.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        }
        popover.behavior = .transient
        popover.animates = true
        let root = PopoverView(openWindow: { [weak self] tab in self?.openWindow(tab) }).environmentObject(monitor)
        let hc = NSHostingController(rootView: root)
        hc.sizingOptions = .preferredContentSize
        popover.contentViewController = hc

        monitor.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusItem() }
            .store(in: &bag)
        updateStatusItem()
        monitor.start()
        if !monitor.isConfigured { openWindow(.settings) }
    }

    private func updateStatusItem() {
        guard let b = statusItem?.button else { return }
        if lastReach != monitor.reach {
            b.image = StatusIcon.image(monitor.reach)
            lastReach = monitor.reach
        }
        let title: String
        switch monitor.settings.barMode {
        case 1: title = " ↓" + Fmt.mbps(monitor.down)
        case 2: title = " ↓" + Fmt.mbps(monitor.down) + " ↑" + Fmt.mbps(monitor.up)
        default: title = ""
        }
        if title != lastTitle {
            b.title = title
            lastTitle = title
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let b = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func openWindow(_ tab: Tab) {
        popover.performClose(nil)
        monitor.selectedTab = tab
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1040, height: 700),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            w.title = "RTR Monitor"
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: MainWindowView().environmentObject(monitor))
            w.setContentSize(NSSize(width: 1040, height: 700))
            w.center()
            w.setFrameAutosaveName("RTRMonitorMainWindow")
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openWindow(monitor.selectedTab)
        return true
    }
}
