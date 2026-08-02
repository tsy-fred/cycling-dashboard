import SwiftUI

struct MaintenanceRecordView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selectedRuleID = ""
    @State private var completionDate = Date()

    private var enabledRules: [MaintenanceRule] {
        store.maintenanceRules.filter(\.enabled)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("记录保养")
                    .font(.dashboardTitle)
                    .foregroundStyle(AppTheme.text)
                Text("选择项目和实际保养时间，App 会从该时间点重新累计提醒周期。")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if enabledRules.isEmpty {
                Text("还没有启用的保养项目，请先在设置中开启或添加项目。")
                    .foregroundStyle(AppTheme.textMuted)
            } else {
                Picker("保养项目", selection: $selectedRuleID) {
                    ForEach(enabledRules) { rule in
                        Text(rule.title).tag(rule.id)
                    }
                }
                .pickerStyle(.menu)

                DatePicker(
                    "保养时间",
                    selection: $completionDate,
                    in: Date.distantPast...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )

                if let selectedRule {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(selectedRule.category, systemImage: selectedRule.icon)
                            .font(.headline)
                            .foregroundStyle(AppTheme.primary)
                        Text(selectedRule.note)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                        Text("下一次提醒：\(selectedRule.intervalSummary)")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                        Text("上次保养：\(selectedRule.lastCompletionSummary)")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .padding(14)
                    .cardStyle()
                }
            }

            Spacer()

            HStack {
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("记录完成") {
                    store.recordMaintenance(id: selectedRuleID, at: completionDate)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.primary)
                .disabled(selectedRuleID.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 520, height: 380)
        .background(AppTheme.background.ignoresSafeArea())
        .onAppear {
            if selectedRuleID.isEmpty {
                selectedRuleID = store.dueMaintenanceRules.first?.id ?? enabledRules.first?.id ?? ""
            }
        }
    }

    private var selectedRule: MaintenanceRule? {
        enabledRules.first { $0.id == selectedRuleID }
    }
}
