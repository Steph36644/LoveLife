import AppKit
import SwiftUI

@main
struct LoveLifeDesktop: App {
    @NSApplicationDelegateAdaptor(DesktopDelegate.self) private var delegate
    @State private var store = PlannerStore()

    var body: some Scene {
        Window("爱生活", id: "planner") {
            PlannerView()
                .environment(store)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .frame(minWidth: 920, minHeight: 560)
        }
        .defaultSize(width: 1120, height: 700)
    }
}

private final class DesktopDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
