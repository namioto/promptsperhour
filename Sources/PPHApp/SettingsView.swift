import SwiftUI

struct SettingsView: View {
    let model: DashboardModel

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        Form {
            Section("General") {
                Picker("Language", selection: Binding(get: { model.language }, set: { model.language = $0 })) {
                    ForEach(AppLanguage.allCases) { lang in
                        if lang == .system { Text("System").tag(lang) } else { Text(verbatim: lang.displayName).tag(lang) }
                    }
                }
                Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                if let error = model.loginItemError {
                    Text("Failed to change login item: \(error)").foregroundStyle(.red)
                } else if model.loginItemNeedsApproval {
                    Text("Allow it in System Settings > General > Login Items").foregroundStyle(.orange)
                }
            }

            Section("Claude Code") {
                LabeledContent("Hooks") {
                    if model.hookInstalled {
                        Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("Not installed", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                if model.canInstallHooks {
                    HStack {
                        Button(model.hookInstalled ? "Reinstall hooks" : "Install hooks") { model.installHooks() }
                        if model.hookInstalled {
                            Button("Remove hooks") { model.removeHooks() }
                        }
                    }
                } else {
                    Text("Run `pph install` to set up hooks").foregroundStyle(.secondary)
                }
                Text("Adds one async hook to ~/.claude/settings.json on first launch and keeps a backup of the original. Without it, nothing is counted.")
                    .font(.caption).foregroundStyle(.secondary)
                if let error = model.hookError {
                    Text("Failed to register hooks: \(error)").foregroundStyle(.red)
                }
            }

            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("GitHub") {
                    Link("namioto/promptsperhour", destination: URL(string: "https://github.com/namioto/promptsperhour")!)
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            Text(verbatim: "© 2026 namioto. MIT License.")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.bottom, 12)
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.locale, model.language.locale)
        .onAppear { model.refreshStatus() }
    }
}
