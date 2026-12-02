import AppKit
import SwiftUI

@main
struct DockAddApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = DockStore()

    var body: some Scene {
        WindowGroup("DockAdd") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 720, minHeight: 300)
        }
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // `swift run` ile başlatıldığında da normal bir pencere uygulaması gibi davransın.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
