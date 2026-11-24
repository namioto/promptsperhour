import AppKit
import SwiftUI

@main
struct PPHApp: App {
    @State private var model = DashboardModel()

    init() {
        // Hide the Dock icon even when running outside the app bundle
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            DashboardView(model: model)
        } label: {
            Text("PPH \(model.snapshot.pph)")
                .monospacedDigit()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
