import AppKit
import SwiftUI

@main
struct LoveLifeDesktop: App {
    @NSApplicationDelegateAdaptor(DesktopDelegate.self) private var delegate

    var body: some Scene {
        Window("爱生活", id: "planner") {
            PlannerView()
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .frame(minWidth: 690, minHeight: 440)
        }
        .defaultSize(width: 880, height: 570)
    }
}

private final class DesktopDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftPM runs a stand-alone executable without an application bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
