import AppKit
import SwiftUI

@main
struct PPHApp: App {
    @State private var model = DashboardModel()
    @State private var updater = Updater()

    init() {
        // Hide the Dock icon even when running outside the app bundle
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            DashboardView(model: model, updater: updater)
        } label: {
            Text("PPH \(model.snapshot.pph)")
                .monospacedDigit()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model, updater: updater)
                .navigationTitle(model.language.localized("PromptsPerHour Settings"))
        }
    }
}
