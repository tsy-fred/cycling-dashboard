import SwiftUI

private enum SidebarMetrics {
    static let cornerRadius: CGFloat = 8
    static let indicatorWidth: CGFloat = 2
}

struct SidebarView: View {
    @Environment(DataStore.self) var store
    @AppStorage("showMaintenanceReminders") private var showReminders = true
    @Binding var selectedRide: Ride?
    @AppStorage("dailyKm") private var dailyKm = Commute.defaultDistance
    @State private var quickEntry: Commute?
    @Binding var page: VehiclePage?
    var onOverview: () -> Void

    var months: [String] {
        Array(Set(store.rides.map { String($0.date.prefix(7)) })).sorted(by: >)
    }

    var body: some View {
        VStack(spacing: 0) {
        List {
            Section {
                navigationItem("骑行总览", "map.fill", selectedRide == nil && page == nil, onOverview)
                ForEach([VehiclePage.calendar, .bike]) { item in
                    navigationItem(item.rawValue, item == .bike ? "bicycle" : "calendar", page == item) {
                        selectedRide = nil
                        page = item
                    }
                }
            }

            ForEach(months, id: \.self) { month in
                Section(monthLabel(month)) {
                    ForEach(sortRides(store.rides.filter { $0.date.hasPrefix(month) }, by: .date, ascending: false)) { ride in
                        let isSelected = selectedRide?.id == ride.id
                        Button {
                            page = nil
                            selectedRide = ride
                        } label: {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(isSelected ? AppTheme.primary : store.color(for: ride.route).opacity(0.5))
                                    .frame(width: SidebarMetrics.indicatorWidth, height: isSelected ? 20 : 12)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(String(ride.date.suffix(5)).replacingOccurrences(of: "-", with: "/"))
                                        .font(.body.weight(isSelected ? .semibold : .medium))
                                        .monospacedDigit()
                                    Text(ride.startTime ?? "时间未记录")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                        .monospacedDigit()
                                }
                                Spacer(minLength: 4)
                                Text(String(format: "%.1f km", ride.distanceKm))
                                    .font(.callout.weight(.medium))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(AppTheme.text)
                            .contentShape(Rectangle())
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(selectionBackground(isSelected))
                        .help(ride.route)
                        .accessibilityLabel("\(ride.date) \(ride.startTime ?? "")，\(String(format: "%.1f", ride.distanceKm)) 公里")
                    }
                }
            }

            if store.rides.isEmpty {
                Text("导入 FIT 文件开始记录")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .listStyle(.sidebar)
        .clipped()
        Divider()
        VStack(alignment: .leading, spacing: 12) {
            if showReminders, let rule = store.dueMaintenanceRules.first(where: { $0.showInDashboard }) ?? store.visibleMaintenanceRules.first {
                let isDue = rule.isDue(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours)
                let progress = min(max(rule.progress(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours), 0), 1)
                Button { selectedRide = nil; page = .bike } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(rule.title, systemImage: "wrench.and.screwdriver")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(AppTheme.text)
                            .lineLimit(1)
                        GeometryReader { bounds in
                            Capsule().fill(Color.primary.opacity(0.10))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(AppTheme.primary)
                                        .frame(width: bounds.size.width * progress)
                                }
                        }
                        .frame(height: 4)
                        Text(isDue ? "需要处理 ›" : rule.remainingSummary(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours))
                            .font(.caption.weight(isDue ? .medium : .regular))
                            .monospacedDigit()
                            .foregroundStyle(isDue ? AppTheme.accentInk : AppTheme.textMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let today = context.date
                let recorded = store.commutes.first { Calendar.current.isDate($0.date, inSameDayAs: today) }
                let hasFit = store.rides.contains { $0.date == Commute.day(today) }
                if let recorded {
                    HStack {
                        Button("已记 " + recorded.km.formatted() + " km") { selectedRide = nil; page = .calendar }
                        if recorded == quickEntry {
                            Button("撤销") {
                                if store.replaceCommutes(store.commutes.filter { $0 != recorded }) { quickEntry = nil }
                            }
                        }
                    }
                } else {
                    Button {
                        let now = Date()
                        if hasFit || store.commutes.contains(where: { Calendar.current.isDateInToday($0.date) }) {
                            selectedRide = nil
                            page = .calendar
                        } else {
                            let entry = Commute(date: now, km: dailyKm)
                            if store.replaceCommutes(store.commutes + [entry]) { quickEntry = entry }
                        }
                    } label: {
                        Label(hasFit ? "核对今日通勤" : "今日通勤 " + dailyKm.formatted() + " km", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CommuteButton())
                    .help(hasFit ? "今天已有 FIT 记录，打开日历核对" : "记录今日通勤，默认距离可在设置中修改")
                }
            }
            if let deleted = store.deletedRide {
                Button("撤销删除 · " + deleted.date) {
                    if store.addRide(deleted) { store.deletedRide = nil }
                }
            }
        }.padding(14)
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 238, max: 300)
    }

    private func selectionBackground(_ active: Bool) -> some View {
        RoundedRectangle(cornerRadius: SidebarMetrics.cornerRadius, style: .continuous)
            .fill(active ? Color.primary.opacity(0.07) : .clear)
    }

    private func navigationItem(_ name: String, _ symbol: String, _ active: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 22)
                    .foregroundStyle(active ? AppTheme.accentInk : AppTheme.textMuted)
                Text(name).font(.system(size: 14, weight: active ? .semibold : .regular))
                Spacer()
            }
            .frame(height: 32).contentShape(Rectangle())
            .foregroundStyle(AppTheme.text)
        }
        .buttonStyle(.plain)
        .listRowBackground(selectionBackground(active))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct CommuteButton: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(height: 36)
            .background(AppTheme.action, in: RoundedRectangle(cornerRadius: SidebarMetrics.cornerRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
