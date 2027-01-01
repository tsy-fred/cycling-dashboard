import SwiftUI

struct StatsSection: View {
    var rides: [Ride]
    var route: String?
    @Binding var month: String?

    var availableMonths: [String] {
        Array(Set(rides.compactMap { $0.date.count >= 7 ? String($0.date.prefix(7)) : nil })).sorted(by: >)
    }

    var filtered: [Ride] {
        guard let month else { return rides }
        return rides.filter { $0.date.hasPrefix(month) }
    }

    var totalDistance: Double { filtered.reduce(0) { $0 + $1.distanceKm } }
    var totalTime: Double { filtered.reduce(0) { $0 + $1.movingTimeMin } }
    var avgSpeed: Double { filtered.movingAverage }
    var maxSpeed: Double { filtered.map { $0.maxSpeedKmh }.max() ?? 0 }
    var totalElev: Double { filtered.reduce(0) { $0 + $1.elevGainM } }
    var totalCalories: Double { filtered.reduce(0) { $0 + $1.calories } }
    var avgHr: Double { let valid = filtered.filter { $0.avgHr > 0 }; return valid.reduce(0) { $0 + $1.avgHr } / Double(max(1, valid.count)) }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpace.md) {
            HStack {
                Text(route == nil ? "骑行统计" : "路线统计")
                    .font(.sectionTitle)
                    .foregroundStyle(AppTheme.text)
                Spacer()
                monthPicker
            }

            RideMetrics(distance: totalDistance, minutes: totalTime, average: avgSpeed,
                        peak: maxSpeed, heart: avgHr, climb: totalElev, calories: totalCalories,
                        count: filtered.count)
        }
    }

    var monthPicker: some View {
        Menu {
            Button("总计") { month = nil }
            if !availableMonths.isEmpty {
                Divider()
                ForEach(availableMonths, id: \.self) { m in
                    Button(monthLabel(m)) { month = m }
                }
            }
        } label: {
            Label(month.map { monthLabel($0) } ?? "全部时间", systemImage: "calendar")
                .font(.callout.weight(.medium)).foregroundStyle(AppTheme.accentInk)
        }
        .menuStyle(.borderlessButton).fixedSize()
    }
}

struct RideMetrics: View {
    let distance, minutes, average, peak, heart, climb, calories: Double
    var count: Int?
    var peakHeart: Double?

    var body: some View {
        VStack(spacing: AppSpace.md) {
            HStack(alignment: .lastTextBaseline, spacing: AppSpace.md) {
                metric("里程", "bicycle", String(format: "%.1f", distance), "km", featured: true)
                metric("移动时间", "clock", formatTime(minutes), "")
                metric("平均速度", "speedometer", String(format: "%.1f", average), "km/h")
                metric("平均心率", "heart", heart > 0 ? String(format: "%.0f", heart) : "—", "bpm")
            }
            Divider()
            HStack(spacing: AppSpace.md) {
                if let count {
                    minor("骑行", "\(count) 次")
                } else {
                    minor("最高心率", (peakHeart ?? 0) > 0 ? String(format: "%.0f bpm", peakHeart ?? 0) : "—")
                }
                minor("爬升", String(format: "%.0f m", climb))
                minor("极速", String(format: "%.1f km/h", peak))
                minor("消耗", String(format: "%.0f kcal", calories))
            }
        }
        .monospacedDigit()
        .padding(.horizontal, AppSpace.xl)
        .padding(.vertical, AppSpace.lg)
        .cardStyle(radius: AppRadius.stat)
    }

    private func minor(_ label: String, _ value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AppSpace.xs) {
                Text(label).foregroundStyle(AppTheme.textMuted)
                Text(value).fontWeight(.medium).foregroundStyle(AppTheme.text)
            }.fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(AppTheme.textMuted)
                Text(value).fontWeight(.medium).foregroundStyle(AppTheme.text)
            }
        }.font(.callout).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metric(_ label: String, _ icon: String, _ value: String, _ unit: String, featured: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: AppSpace.xs) {
            HStack(spacing: AppSpace.xxs) {
                Image(systemName: icon)
                    .foregroundStyle(featured ? AppTheme.accentInk : AppTheme.textMuted)
                Text(label)
                    .foregroundStyle(AppTheme.textMuted)
            }
            .font(.system(size: 13, weight: .medium))
            HStack(alignment: .firstTextBaseline, spacing: AppSpace.xxs) {
                Text(value)
                    .font(.system(size: featured ? 36 : 24, weight: .semibold))
                    .foregroundStyle(AppTheme.text)
                if !unit.isEmpty {
                    Text(unit)
                        .font(featured ? .system(size: 13, weight: .regular) : .caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
            }.lineLimit(1).minimumScaleFactor(0.58)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
