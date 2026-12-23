import SwiftUI
import AppKit

extension AppearancePreference {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct SettingsView: View {
    @Environment(DataStore.self) private var store
    @AppStorage("appearance") private var appearanceRaw = AppearancePreference.system.rawValue
    @AppStorage("showMaintenanceReminders") private var showMaintenanceReminders = true
    @State private var showResetConfirmation = false
    @State private var ruleToDelete: MaintenanceRule?

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("通用", systemImage: "gearshape") }
            maintenanceTab
                .tabItem { Label("保养提醒", systemImage: "wrench.and.screwdriver.fill") }
            AISettingsView()
                .tabItem { Label("AI", systemImage: "sparkles") }
            dataTab
                .tabItem { Label("数据", systemImage: "externaldrive") }
        }
        .tint(AppTheme.accentInk)
        .frame(width: 760, height: 650)
        .preferredColorScheme(selectedAppearance.colorScheme)
        .onChange(of: appearanceRaw) { _, newValue in
            if newValue == AppearancePreference.dark.rawValue {
                NSApp.appearance = NSAppearance(named: .darkAqua)
            } else if newValue == AppearancePreference.light.rawValue {
                NSApp.appearance = NSAppearance(named: .aqua)
            } else {
                NSApp.appearance = nil
                UserDefaults.standard.set(NSApp.effectiveAppearance.name == .darkAqua, forKey: "darkMode")
            }
        }
        .alert("恢复默认保养规则？", isPresented: $showResetConfirmation) {
            Button("取消", role: .cancel) {}
            Button("恢复默认", role: .destructive) { store.resetMaintenanceDefaults() }
        } message: {
            Text("自定义项目、保养历史、完成记录和你调整过的周期都会被重置。")
        }
        .alert("删除自定义保养项目？", isPresented: Binding(
            get: { ruleToDelete != nil },
            set: { if !$0 { ruleToDelete = nil } }
        )) {
            Button("取消", role: .cancel) { ruleToDelete = nil }
            Button("删除", role: .destructive) {
                if let ruleToDelete { store.removeMaintenanceRule(id: ruleToDelete.id) }
                ruleToDelete = nil
            }
        } message: {
            Text("“\(ruleToDelete?.title ?? "")”及其计时记录将被删除，无法撤销。")
        }
    }

    private var selectedAppearance: AppearancePreference {
        AppearancePreference(rawValue: appearanceRaw) ?? .system
    }

    private var generalTab: some View {
        Form {
            Section("外观") {
                Picker("主题", selection: $appearanceRaw) {
                    ForEach(AppearancePreference.allCases) { preference in
                        Text(preference.title).tag(preference.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Text("自动会跟随 macOS 外观；明亮和暗调会立即应用到看板。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            CommutePreferences()

            Section("看板") {
                Toggle("显示侧边栏保养提醒", isOn: $showMaintenanceReminders)
                Text("关闭后隐藏侧边栏底部的保养提醒，保养记录仍然保留。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            Section("快捷操作") {
                HStack {
                    Text("导入 FIT 文件")
                    Spacer()
                    Text("⌘ O")
                        .foregroundStyle(AppTheme.textMuted)
                }
                HStack {
                    Text("刷新数据")
                    Spacer()
                    Text("⌘ R")
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }

    private var maintenanceTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("保养提醒")
                        .font(.dashboardTitle)
                        .foregroundStyle(AppTheme.text)
                    Text("周期是可调整的起始建议。雨天、泥地、砂石路或出现异响时，请以实际车况为准提前保养。")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                    Text("默认分为三类：日常自维护、小保养（车店清洁检查与基础调校）、大保养（长期全面维护）。")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Toggle("启用保养提醒", isOn: $showMaintenanceReminders)
                    Divider()
                    HStack {
                        Text("当前累计")
                        Spacer()
                        Text(String(format: "%.1f km · %.1f 小时", store.totalDistanceKm, store.totalRideHours))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .padding(16)
                .cardStyle()

                chainLubeSettings

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("保养项目")
                            .font(.sectionTitle)
                            .foregroundStyle(AppTheme.text)
                        Spacer()
                        Button {
                            store.addCustomMaintenanceRule()
                        } label: {
                            Label("添加自定义", systemImage: "plus")
                        }
                        .buttonStyle(.bordered)
                    }

                    ForEach(store.maintenanceRules) { rule in
                        MaintenanceRuleEditor(
                            rule: binding(for: rule),
                            onReset: { store.resetMaintenanceRule(id: rule.id) },
                            onDateChange: { store.updateMaintenanceDate(id: rule.id, date: $0) },
                            onDelete: rule.isBuiltIn ? nil : { ruleToDelete = rule }
                        )
                    }
                }

                Button("恢复默认规则", role: .destructive) {
                    showResetConfirmation = true
                }
                .buttonStyle(.borderless)
            }
            .padding(20)
        }
    }

    private var chainLubeSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("链条润滑")
                .font(.sectionTitle)
                .foregroundStyle(AppTheme.text)

            Picker("润滑类型", selection: Binding(
                get: { store.maintenancePreferences.chainLubeType },
                set: { store.setChainLubeType($0) }
            )) {
                ForEach(ChainLubeType.allCases) { type in
                    Text(type.title).tag(type)
                }
            }
            .pickerStyle(.segmented)

            Text(store.maintenancePreferences.chainLubeType.detail)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)

            HStack {
                Text("当前类型提醒间隔")
                Spacer()
                TextField("公里", value: Binding(
                    get: { store.chainLubeInterval() },
                    set: { store.updateChainLubeInterval($0) }
                ), format: .number)
                .frame(width: 90)
                .textFieldStyle(.roundedBorder)
                Text("km")
                    .foregroundStyle(AppTheme.textMuted)
            }
            Text("干性油、湿性油和蜡性润滑分别保存自己的间隔；切换类型不会覆盖其他类型的设置。")
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(16)
        .cardStyle()
    }

    private var dataTab: some View {
        Form {
            Section("项目文件夹") {
                Text(store.projectRoot.path)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .textSelection(.enabled)
                Button("选择其他项目文件夹") {
                    NotificationCenter.default.post(name: .selectProjectRoot, object: nil)
                }
            }

            Section("数据概览") {
                LabeledContent("骑行记录", value: "\(store.rides.count) 条")
                LabeledContent("累计距离", value: String(format: "%.1f km", store.totalDistanceKm))
                LabeledContent("保养项目", value: "\(store.maintenanceRules.count) 项")
                LabeledContent("已到期", value: "\(store.dueMaintenanceRules.count) 项")
            }

            Section {
                Text("保养记录保存在项目文件夹的 data/maintenance.json，不会改写已有的 rides.json。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }

    private func binding(for rule: MaintenanceRule) -> Binding<MaintenanceRule> {
        Binding(
            get: { store.maintenanceRules.first(where: { $0.id == rule.id }) ?? rule },
            set: { store.updateMaintenanceRule($0) }
        )
    }
}

private struct MaintenanceRuleEditor: View {
    @Binding var rule: MaintenanceRule
    let onReset: () -> Void
    let onDateChange: (Date) -> Void
    let onDelete: (() -> Void)?
    @State private var showRestartConfirmation = false

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                TextField("项目名称", text: $rule.title)
                    .textFieldStyle(.roundedBorder)

                TextField("备注", text: $rule.note, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)

                Toggle("启用此项目", isOn: $rule.enabled)
                Toggle("在侧边栏显示", isOn: $rule.showInDashboard)
                DatePicker(
                    rule.hasRecordedCompletion ? "上次保养时间" : "计时起点",
                    selection: Binding(
                        get: { rule.lastCompletedAt ?? Date() },
                        set: {
                            rule.lastCompletedAt = $0
                            onDateChange($0)
                        }
                    ),
                    in: Date.distantPast...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )
                Toggle("已记录真实保养", isOn: $rule.hasRecordedCompletion)
                intervalEditor

                HStack {
                    Button("重新计时") { showRestartConfirmation = true }
                        .buttonStyle(.borderless)
                    if let onDelete {
                        Spacer()
                        Button("删除", role: .destructive, action: onDelete)
                            .buttonStyle(.borderless)
                    }
                }
            }
            .padding(.top, 8)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: rule.icon)
                    .foregroundStyle(rule.category == "大保养" ? AppTheme.accentYellow : AppTheme.primary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.title)
                        .foregroundStyle(AppTheme.text)
                    Text("\(rule.category) · \(rule.intervalSummary)")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                    Text("上次保养：\(rule.lastCompletionSummary)")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                Spacer()
                Toggle("", isOn: $rule.enabled)
                    .labelsHidden()
            }
        }
        .padding(14)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.border.opacity(0.6), lineWidth: 1)
        }
        .alert("重新开始保养计时？", isPresented: $showRestartConfirmation) {
            Button("取消", role: .cancel) {}
            Button("重新计时", action: onReset)
        } message: {
            Text("将以现在的日期和累计骑行数据重新计时；此操作不代表实际完成了一次保养。")
        }
    }

    private var intervalEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("提醒触发条件（任一达到即提醒）")
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textMuted)
            intervalField(title: "累计里程", unit: "km", value: Binding(
                get: { rule.intervalKm ?? 0 },
                set: { rule.intervalKm = $0 > 0 ? $0 : nil }
            ), enabled: Binding(
                get: { rule.intervalKm != nil },
                set: { if $0 { rule.intervalKm = rule.intervalKm ?? 100 } else { rule.intervalKm = nil } }
            ))
            intervalField(title: "日历时间", unit: "天", value: Binding(
                get: { Double(rule.intervalDays ?? 0) },
                set: { rule.intervalDays = $0 > 0 ? Int($0) : nil }
            ), enabled: Binding(
                get: { rule.intervalDays != nil },
                set: { if $0 { rule.intervalDays = rule.intervalDays ?? 30 } else { rule.intervalDays = nil } }
            ))
            intervalField(title: "骑行时间", unit: "小时", value: Binding(
                get: { rule.intervalHours ?? 0 },
                set: { rule.intervalHours = $0 > 0 ? $0 : nil }
            ), enabled: Binding(
                get: { rule.intervalHours != nil },
                set: { if $0 { rule.intervalHours = rule.intervalHours ?? 25 } else { rule.intervalHours = nil } }
            ))
        }
    }

    private func intervalField(title: String, unit: String, value: Binding<Double>, enabled: Binding<Bool>) -> some View {
        HStack {
            Toggle(title, isOn: enabled)
                .frame(width: 150, alignment: .leading)
            TextField("", value: value, format: .number)
                .frame(width: 90)
                .textFieldStyle(.roundedBorder)
                .disabled(!enabled.wrappedValue)
            Text(unit)
                .foregroundStyle(AppTheme.textMuted)
        }
    }
}

struct CommutePreferences: View {
    @AppStorage("dailyKm") private var dailyKm = Commute.defaultDistance
    @State private var draft = ""
    @FocusState private var editing: Bool

    private var distance: Double? {
        Commute.parseDistance(draft)
    }

    var body: some View {
        Section("日常通勤") {
            LabeledContent {
                HStack(spacing: 8) {
                    TextField("公里数", text: $draft)
                        .labelsHidden().textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                        .frame(width: 88).focused($editing)
                        .onSubmit { commit() }
                        .onChange(of: editing) { _, active in if !active { commit() } }
                    Text("km").foregroundStyle(.secondary)
                    Button("应用") { commit() }.disabled(distance == nil || distance == dailyKm)
                }
            } label: {
                Label("每日默认距离", systemImage: "bicycle").foregroundStyle(AppTheme.accentInk)
            }
            if distance == nil {
                Label("请输入至少 0.001 km 的距离，当前仍为 \(dailyKm.formatted()) km。", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
            } else {
                Text("按一天的往返总里程填写。侧栏快捷记录和日历使用此值，已记录的里程保持不变。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { draft = String(dailyKm) }
        .onChange(of: dailyKm) { _, new in draft = String(new) }
    }

    private func commit() {
        if let distance { dailyKm = distance }
    }
}
