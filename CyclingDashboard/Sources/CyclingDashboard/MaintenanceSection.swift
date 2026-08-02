import SwiftUI

struct MaintenanceSection: View {
    @Environment(DataStore.self) private var store
    @AppStorage("showMaintenanceReminders") private var showReminders = true

    var body: some View {
        if showReminders {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Label("保养提醒", systemImage: "wrench.and.screwdriver.fill")
                        .font(.sectionTitle)
                        .foregroundStyle(AppTheme.text)
                    Spacer()
                    if !store.dueMaintenanceRules.isEmpty {
                        Text("需要处理 \(store.dueMaintenanceRules.count) 项")
                            .font(.cardLabel)
                            .foregroundStyle(AppTheme.danger)
                    } else {
                        Text("保养进度")
                            .font(.cardLabel)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    SettingsLink {
                        Image(systemName: "gearshape")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(AppTheme.textMuted)
                    .help("打开保养设置")
                }

                if store.visibleMaintenanceRules.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(AppTheme.primary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("还没有启用的保养项目")
                                .font(.headline)
                                .foregroundStyle(AppTheme.text)
                            Text("打开设置添加或启用保养规则。")
                                .font(.caption)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .cardStyle()
                } else {
                    VStack(spacing: 10) {
                        ForEach(store.visibleMaintenanceRules) { rule in
                            MaintenanceProgressRow(
                                rule: rule,
                                totalDistanceKm: store.totalDistanceKm,
                                totalRideHours: store.totalRideHours,
                                onComplete: { store.completeMaintenance(id: rule.id) }
                            )
                        }
                    }
                    .padding(12)
                    .cardStyle()
                }
            }
        }
    }
}

private struct MaintenanceProgressRow: View {
    let rule: MaintenanceRule
    let totalDistanceKm: Double
    let totalRideHours: Double
    let onComplete: () -> Void

    var isDue: Bool {
        rule.isDue(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: rule.icon)
                .font(.title3)
                .foregroundStyle(isDue ? AppTheme.danger : rule.category == "大保养" ? AppTheme.accentYellow : AppTheme.primary)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(rule.title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Text(rule.category)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(AppTheme.surfaceHover, in: Capsule())
                }
                Text("上次：\(rule.lastCompletionDetail)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                Text("周期：\(rule.intervalSummary)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Text(rule.remainingSummary(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isDue ? AppTheme.danger : AppTheme.textMuted)
                    .multilineTextAlignment(.trailing)
                if isDue {
                    Button("记录完成", action: onComplete)
                        .buttonStyle(.borderedProminent)
                        .tint(AppTheme.primary)
                }
            }
        }
        .padding(12)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isDue ? AppTheme.danger.opacity(0.45) : AppTheme.border.opacity(0.6), lineWidth: 1)
        }
    }
}

struct SidebarMaintenanceSection: View {
    @Environment(DataStore.self) private var store
    @AppStorage("showMaintenanceReminders") private var showReminders = true

    private var rules: [MaintenanceRule] {
        store.visibleMaintenanceRules
    }

    var body: some View {
        if showReminders, !rules.isEmpty {
            Section {
                HStack {
                    Label("保养", systemImage: "wrench.and.screwdriver.fill")
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Spacer()
                    let dueCount = rules.filter {
                        $0.isDue(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours)
                    }.count
                    if dueCount > 0 {
                        Text("\(dueCount) 项到期")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(AppTheme.danger)
                    }
                    SettingsLink {
                        Image(systemName: "gearshape")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(AppTheme.textMuted)
                }

                ForEach(rules) { rule in
                    SidebarMaintenanceRow(
                        rule: rule,
                        totalDistanceKm: store.totalDistanceKm,
                        totalRideHours: store.totalRideHours,
                        onComplete: { store.completeMaintenance(id: rule.id) }
                    )
                    .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                }
            }
        }
    }
}

private struct SidebarMaintenanceRow: View {
    let rule: MaintenanceRule
    let totalDistanceKm: Double
    let totalRideHours: Double
    let onComplete: () -> Void

    private var isDue: Bool {
        rule.isDue(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
    }

    private var remainingProgress: Double {
        max(0, min(1, rule.remainingProgress(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: rule.icon)
                    .font(.caption)
                    .foregroundStyle(isDue ? AppTheme.danger : AppTheme.primary)
                    .frame(width: 16)
                Text(rule.title)
                    .font(.body)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                Spacer()
                if isDue {
                    Button("完成", action: onComplete)
                        .font(.caption2.weight(.medium))
                        .buttonStyle(.borderless)
                        .foregroundStyle(AppTheme.danger)
                }
            }

            Text("上次：\(rule.lastCompletionDetail)")
                .font(.caption2)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)

            HStack(spacing: 6) {
                ProgressView(value: remainingProgress)
                    .progressViewStyle(.linear)
                    .tint(isDue ? AppTheme.danger : AppTheme.primary)
                Text("\(Int((remainingProgress * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(isDue ? AppTheme.danger : AppTheme.textMuted)
                    .frame(width: 32, alignment: .trailing)
            }

            Text(rule.remainingSummary(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours))
                .font(.caption2)
                .foregroundStyle(isDue ? AppTheme.danger : AppTheme.textMuted)
                .lineLimit(1)
        }
    }
}
