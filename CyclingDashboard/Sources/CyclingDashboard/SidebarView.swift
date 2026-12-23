import SwiftUI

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
                        Button {
                            page = nil
                            selectedRide = ride
                        } label: {
                            HStack(spacing: 8) {
                                Capsule().fill(selectedRide?.id == ride.id ? AppTheme.primary : store.color(for: ride.route).opacity(0.62))
                                    .frame(width: 3, height: selectedRide?.id == ride.id ? 28 : 14)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(String(ride.date.suffix(5)).replacingOccurrences(of: "-", with: "/"))
                                        .font(.body.weight(.medium))
                                    Text(ride.startTime ?? "时间未记录")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                Spacer(minLength: 4)
                                Text(String(format: "%.1f km", ride.distanceKm))
                                    .font(.callout.weight(.medium))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(selectedRide?.id == ride.id ? AppTheme.accentInk : AppTheme.text)
                            .contentShape(Rectangle())
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(selectionBackground(selectedRide?.id == ride.id))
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
                Button { selectedRide = nil; page = .bike } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(rule.title, systemImage: "wrench.and.screwdriver")
                            .font(.callout.weight(.semibold))
                        GeometryReader { bounds in
                            Capsule().fill(AppTheme.primary.opacity(0.17))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(AppTheme.primary.gradient)
                                        .frame(width: bounds.size.width * rule.progress(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours))
                                }
                        }.frame(height: 4)
                        Text(rule.isDue(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours)
                             ? "需要处理 ›" : rule.remainingSummary(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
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
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(active ? AppTheme.accentWash : .clear)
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
            .foregroundStyle(active ? AppTheme.accentInk : AppTheme.text)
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
            .foregroundStyle(.white).frame(height: 38)
            .background(LinearGradient(colors: [Color(hex: "#DB5107"), AppTheme.action], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 12))
            .shadow(color: AppTheme.primary.opacity(0.21), radius: 6, y: 3)
            .opacity(configuration.isPressed ? 0.81 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
