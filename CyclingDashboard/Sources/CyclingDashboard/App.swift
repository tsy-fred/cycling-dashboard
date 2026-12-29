import SwiftUI
import AppKit

@main
struct CyclingDashboardApp: App {
    @State private var store = DataStore()
    @State private var showClearConfirm = false
    @State private var showSyncResult = false
    @State private var syncMessage = ""
    @State private var syncing = false

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "appearance") == nil {
            let legacyAppearance = (defaults.object(forKey: "darkMode") as? Bool).map { $0 ? AppearancePreference.dark.rawValue : AppearancePreference.light.rawValue }
            defaults.set(legacyAppearance ?? AppearancePreference.system.rawValue, forKey: "appearance")
        }
        defaults.register(defaults: [
            "darkMode": NSApp.effectiveAppearance.name == .darkAqua,
            "appearance": AppearancePreference.system.rawValue,
            "showMaintenanceReminders": true,
            "ai.provider": AIProvider.openAI.rawValue,
            "ai.baseURL": AIProvider.openAI.defaultBaseURL,
            "ai.model": AIProvider.openAI.defaultModel,
            "ai.includeLocation": true,
        ])
    }

    var body: some Scene {
        WindowGroup("Cycling Catalog") {
            DashboardView()
                .environment(store)
                .frame(minWidth: 1080, minHeight: 760)
                .alert("清空正式骑行和地标？", isPresented: $showClearConfirm) {
                    Button("取消", role: .cancel) {}
                    Button("清空", role: .destructive) { store.clearAll() }
                } message: {
                    Text("\(store.rides.count) 条骑行记录和 \(store.locations.count) 个地标将被移除。保留通勤与保养记录。")
                }
                .alert("Obsidian 同步", isPresented: $showSyncResult) {
                    Button("好", role: .cancel) {}
                } message: {
                    Text(syncMessage)
                }
        }
        .windowStyle(.automatic)
        Settings {
            SettingsView()
                .environment(store)
        }
        .commands {
            CommandMenu("骑行") {
                Button("导入 .fit 文件") {
                    NotificationCenter.default.post(name: .importFit, object: nil)
                }
                .keyboardShortcut("O", modifiers: .command)

                Button("刷新数据") {
                    store.load()
                }
                .keyboardShortcut("R", modifiers: .command)

                Button(syncing ? "同步中…" : "同步到 Obsidian") {
                    syncing = true
                    Task {
                        syncMessage = await ObsidianSync(projectRoot: store.projectRoot).sync()
                        syncing = false
                        showSyncResult = true
                    }
                }
                .keyboardShortcut("S", modifiers: [.command, .shift])
                .disabled(syncing)

                Divider()

                Button("清空正式骑行和地标", role: .destructive) {
                    showClearConfirm = true
                }
                .keyboardShortcut("D", modifiers: [.command, .shift])
            }
            CommandMenu("项目") {
                Button("选择项目文件夹") {
                    NotificationCenter.default.post(name: .selectProjectRoot, object: nil)
                }
                .keyboardShortcut("P", modifiers: .command)
            }
        }
    }
}

extension Notification.Name {
    static let importFit = Notification.Name("importFit")
    static let selectProjectRoot = Notification.Name("selectProjectRoot")
}
