import SwiftUI

struct RecentRidesSection: View {
    var rides: [Ride]
    var route: String?
    @Binding var showAllRides: Bool
    @Binding var selectedRide: Ride?

    var recentRides: [Ride] {
        Array(sortRides(rides, by: .date, ascending: false).prefix(5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpace.md) {
            HStack {
                Text("最近骑行")
                    .font(.sectionTitle)
                    .foregroundStyle(AppTheme.text)
                Spacer()
                if rides.count > 5 {
                    Button("查看全部") {
                        showAllRides = true
                    }
                    .font(.callout.weight(.medium))
                    .foregroundStyle(AppTheme.accentInk)
                }
            }

            LazyVStack(spacing: AppSpace.sm) {
                ForEach(recentRides) { ride in
                    Button {
                        selectedRide = ride
                    } label: {
                        RecentRideRow(ride: ride)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct RecentRideRow: View {
    @Environment(DataStore.self) var store
    var ride: Ride

    var body: some View {
        let laps = lapsCount(for: ride)
        HStack(spacing: AppSpace.lg) {
            VStack(alignment: .leading, spacing: AppSpace.xxs) {
                Text(ride.route.isEmpty ? "未命名" : ride.route)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                Text("\(ride.date)  \(ride.startTime ?? "") - \(ride.endTime ?? "")")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.textMuted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: AppSpace.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(String(format: "%.1f", ride.distanceKm))
                        .font(.system(size: 20, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.text)
                    Text("km")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                if laps > 0 {
                    Text("\(laps) 圈")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textMuted.opacity(0.75))
        }
        .padding(.horizontal, AppSpace.lg)
        .padding(.vertical, AppSpace.md)
        .cardStyle()
    }
}

struct RideDetailSheet: View {
    var ride: Ride
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            RideDetailView(ride: ride)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                }
        }
    }
}

enum RideSortKey: String, CaseIterable {
    case date = "日期"
    case distance = "距离"
    case speed = "均速"
    case elev = "爬升"
}

func ridePrecedes(_ a: Ride, _ b: Ride) -> Bool {
    let left = "\(a.date) \(a.startTime ?? "00:00")"
    let right = "\(b.date) \(b.startTime ?? "00:00")"
    if left == right { return a.id < b.id }
    return left < right
}

func sortRides(_ rides: [Ride], by key: RideSortKey, ascending: Bool) -> [Ride] {
    rides.sorted { a, b in
        switch key {
        case .date:
            return ascending ? ridePrecedes(a, b) : ridePrecedes(b, a)
        case .distance:
            if a.distanceKm == b.distanceKm { return a.id < b.id }
            return ascending ? a.distanceKm < b.distanceKm : a.distanceKm > b.distanceKm
        case .speed:
            if a.avgSpeedKmh == b.avgSpeedKmh { return a.id < b.id }
            return ascending ? a.avgSpeedKmh < b.avgSpeedKmh : a.avgSpeedKmh > b.avgSpeedKmh
        case .elev:
            if a.elevGainM == b.elevGainM { return a.id < b.id }
            return ascending ? a.elevGainM < b.elevGainM : a.elevGainM > b.elevGainM
        }
    }
}

struct RidesListSheet: View {
    var rides: [Ride]
    var route: String?
    @Environment(\.dismiss) var dismiss
    @State private var sortKey: RideSortKey = .date
    @State private var sortAsc = false

    var sortedRides: [Ride] {
        sortRides(rides, by: sortKey, ascending: sortAsc)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: AppSpace.sm) {
                    ForEach(sortedRides) { ride in
                        NavigationLink(destination: RideDetailView(ride: ride)) {
                            RecentRideRow(ride: ride)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle(route ?? "全部骑行")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem {
                    Menu {
                        Picker("排序", selection: $sortKey) {
                            ForEach(RideSortKey.allCases, id: \.self) { key in
                                Text(key.rawValue).tag(key)
                            }
                        }
                        Toggle("升序", isOn: $sortAsc)
                    } label: {
                        Label("排序", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
        }
    }
}
