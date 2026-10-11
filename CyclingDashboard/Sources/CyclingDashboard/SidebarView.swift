import SwiftUI

struct SidebarView: View {
    @Environment(DataStore.self) var store
    @AppStorage("showMaintenanceReminders") private var showReminders = true
    @Binding var selectedRide: Ride?
    var onOverview: () -> Void

    var months: [String] {
        Array(Set(store.rides.map { String($0.date.prefix(7)) })).sorted(by: >)
    }

    var body: some View {
        VStack(spacing: 0) {
        List {
            Section {
                Button(action: onOverview) {
                    Label("骑行总览", systemImage: "map")
                        .foregroundStyle(AppTheme.text)
                }
                .buttonStyle(.plain)
                .listRowBackground(selectedRide == nil ? AppTheme.primary.opacity(0.1) : nil)
            }

            ForEach(months, id: \.self) { month in
                Section(monthLabel(month)) {
                    ForEach(sortRides(store.rides.filter { $0.date.hasPrefix(month) }, by: .date, ascending: false)) { ride in
                        Button {
                            selectedRide = ride
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(String(ride.date.suffix(5)))
                                        .font(.headline)
                                    Text(ride.startTime ?? "时间未记录")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                Spacer(minLength: 4)
                                Text(String(format: "%.1f km", ride.distanceKm))
                                    .font(.caption)
                                    .monospacedDigit()
                            }
                            .foregroundStyle(selectedRide?.id == ride.id ? AppTheme.primary : AppTheme.text)
                            .contentShape(Rectangle())
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(selectedRide?.id == ride.id ? AppTheme.primary.opacity(0.1) : nil)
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
        if showReminders, !store.visibleMaintenanceRules.isEmpty {
            Divider()
            List { SidebarMaintenanceSection() }
                .listStyle(.sidebar)
                .frame(height: min(280, CGFloat(60 + store.visibleMaintenanceRules.count * 100)))
                .clipped()
                .background(AppTheme.background)
        }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
    }
}
