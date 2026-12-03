import SwiftUI

@main
struct RTRMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // The app lives in the menu bar; windows are managed by AppDelegate.
        Settings { EmptyView() }
    }
}
