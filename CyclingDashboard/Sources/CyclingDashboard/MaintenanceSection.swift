import SwiftUI

private let maintenanceApproachingThreshold: Double = 0.2

private enum MaintenanceTone {
    case due
    case approaching
    case normal

    var foreground: Color {
        switch self {
        case .due: return AppTheme.badInk
        case .approaching: return AppTheme.waitInk
        case .normal: return AppTheme.textMuted
        }
    }

    var background: Color {
        switch self {
        case .due: return AppTheme.badBg
        case .approaching: return AppTheme.waitBg
        case .normal: return AppTheme.neutralSoftBg
        }
    }
}

private struct MaintenanceStatusPill: View {
    let text: String
    let tone: MaintenanceTone
    var cornerRadius: CGFloat = AppRadius.pill

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(tone.foreground)
            .padding(.horizontal, AppSpace.sm)
            .padding(.vertical, 3)
            .background(
                tone.background,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
    }
}

struct MaintenanceSection: View {
    @Environment(DataStore.self) private var store
    @AppStorage("showMaintenanceReminders") private var showReminders = true

    var body: some View {
        if showReminders {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Label("保养提醒", systemImage: "wrench.and.screwdriver.fill")
                        .font(.sectionTitle)
                        .foregroundStyle(AppTheme.text)
                    Spacer()
                    if !store.dueMaintenanceRules.isEmpty {
                        MaintenanceStatusPill(
                            text: "\(store.dueMaintenanceRules.count) 项已到期",
                            tone: .due
                        )
                    } else if !store.visibleMaintenanceRules.isEmpty {
                        MaintenanceStatusPill(
                            text: "全部正常",
                            tone: .normal
                        )
                    }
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
                    let rules = store.visibleMaintenanceRules
                    VStack(spacing: 0) {
                        ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                            MaintenanceProgressRow(
                                rule: rule,
                                totalDistanceKm: store.totalDistanceKm,
                                totalRideHours: store.totalRideHours,
                                onComplete: { store.completeMaintenance(id: rule.id) }
                            )
                            if index < rules.count - 1 {
                                Divider()
                                    .overlay(AppTheme.divider)
                                    .padding(.leading, 60)
                            }
                        }
                    }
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

    private var isDue: Bool {
        rule.isDue(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
    }

    private var remainingProgress: Double {
        max(0, min(1, rule.remainingProgress(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)))
    }

    private var tone: MaintenanceTone {
        if isDue { return .due }
        if remainingProgress <= maintenanceApproachingThreshold { return .approaching }
        return .normal
    }

    private var statusText: String {
        rule.remainingSummary(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
    }

    var body: some View {
        HStack(alignment: .center, spacing: AppSpace.md) {
            Image(systemName: rule.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tone.foreground)
                .frame(width: 32, height: 32)
                .background(
                    tone.background,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(rule.title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    Text(rule.category)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(.horizontal, AppSpace.xs)
                        .padding(.vertical, 2)
                        .background(
                            AppTheme.neutralSoftBg,
                            in: RoundedRectangle(cornerRadius: AppRadius.tag, style: .continuous)
                        )
                }
                Text("上次：\(rule.lastCompletionDetail)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
                Text("周期：\(rule.intervalSummary)")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 6) {
                MaintenanceStatusPill(text: statusText, tone: tone)
                if isDue {
                    Button("记录完成", action: onComplete)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(AppTheme.action)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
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
                        MaintenanceStatusPill(
                            text: "\(dueCount) 项已到期",
                            tone: .due,
                            cornerRadius: AppRadius.tag
                        )
                    }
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

    private var tone: MaintenanceTone {
        if isDue { return .due }
        if remainingProgress <= maintenanceApproachingThreshold { return .approaching }
        return .normal
    }

    private var statusText: String {
        rule.remainingSummary(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: rule.icon)
                    .font(.caption)
                    .foregroundStyle(tone.foreground)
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
                        .foregroundStyle(AppTheme.action)
                }
            }

            Text("上次：\(rule.lastCompletionDetail)")
                .font(.caption2)
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)

            HStack(spacing: 6) {
                ProgressView(value: remainingProgress)
                    .progressViewStyle(.linear)
                    .tint(tone == .due ? AppTheme.badInk : (tone == .approaching ? AppTheme.waitInk : AppTheme.primary))
                Text("\(Int((remainingProgress * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(tone.foreground)
                    .frame(width: 32, alignment: .trailing)
            }

            if isDue {
                MaintenanceStatusPill(
                    text: statusText,
                    tone: .due,
                    cornerRadius: AppRadius.tag
                )
            } else {
                Text(statusText)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(tone.foreground)
                    .lineLimit(1)
            }
        }
    }
}
