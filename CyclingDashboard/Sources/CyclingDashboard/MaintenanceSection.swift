import SwiftUI

// Local palette & geometry constants (candidates to consolidate into Theme.swift)
private enum MaintenanceStyle {
    static let tagCornerRadius: CGFloat = 4
    static let pillCornerRadius: CGFloat = 5
    static let iconWellCornerRadius: CGFloat = 8
    static let approachingThreshold: Double = 0.2

    static var dangerInk: Color {
        AppTheme.isDark ? Color(hex: "#FCA5A5") : Color(hex: "#B91C1C")
    }

    static var dangerSoftBg: Color {
        AppTheme.isDark ? AppTheme.danger.opacity(0.20) : Color(hex: "#FEE2E2")
    }

    static var warningInk: Color {
        AppTheme.isDark ? Color(hex: "#FCD34D") : Color(hex: "#92400E")
    }

    static var warningSoftBg: Color {
        AppTheme.isDark ? AppTheme.accentYellow.opacity(0.18) : Color(hex: "#FEF3C7")
    }

    static var neutralInk: Color {
        AppTheme.textMuted
    }

    static var neutralSoftBg: Color {
        AppTheme.isDark ? Color.white.opacity(0.08) : Color(hex: "#F1F1F3")
    }

    static var dividerColor: Color {
        AppTheme.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
    }
}

private enum MaintenanceTone {
    case due
    case approaching
    case normal

    var foreground: Color {
        switch self {
        case .due: return MaintenanceStyle.dangerInk
        case .approaching: return MaintenanceStyle.warningInk
        case .normal: return MaintenanceStyle.neutralInk
        }
    }

    var background: Color {
        switch self {
        case .due: return MaintenanceStyle.dangerSoftBg
        case .approaching: return MaintenanceStyle.warningSoftBg
        case .normal: return MaintenanceStyle.neutralSoftBg
        }
    }
}

private struct MaintenanceStatusPill: View {
    let text: String
    let tone: MaintenanceTone
    var cornerRadius: CGFloat = MaintenanceStyle.pillCornerRadius

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(tone.foreground)
            .padding(.horizontal, 8)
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
                                    .overlay(MaintenanceStyle.dividerColor)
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
        if remainingProgress <= MaintenanceStyle.approachingThreshold { return .approaching }
        return .normal
    }

    private var statusText: String {
        rule.remainingSummary(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: rule.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tone.foreground)
                .frame(width: 32, height: 32)
                .background(
                    tone.background,
                    in: RoundedRectangle(cornerRadius: MaintenanceStyle.iconWellCornerRadius, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(rule.title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    Text(rule.category)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(MaintenanceStyle.neutralInk)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            MaintenanceStyle.neutralSoftBg,
                            in: RoundedRectangle(cornerRadius: MaintenanceStyle.tagCornerRadius, style: .continuous)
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
                            cornerRadius: MaintenanceStyle.tagCornerRadius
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
        if remainingProgress <= MaintenanceStyle.approachingThreshold { return .approaching }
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
                    .tint(tone == .due ? MaintenanceStyle.dangerInk : (tone == .approaching ? MaintenanceStyle.warningInk : AppTheme.primary))
                Text("\(Int((remainingProgress * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(tone.foreground)
                    .frame(width: 32, alignment: .trailing)
            }

            if isDue {
                MaintenanceStatusPill(
                    text: statusText,
                    tone: .due,
                    cornerRadius: MaintenanceStyle.tagCornerRadius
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
