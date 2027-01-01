import SwiftUI
import Charts

struct MonthStat: Identifiable {
    var id: String { key }
    var key: String
    var label: String
    var distance: Double
    var avgSpeed: Double
    var count: Int
}

func monthLabel(_ key: String) -> String {
    let parts = key.split(separator: "-")
    guard parts.count == 2, let m = Int(parts[1]) else { return key }
    let currentYear = Calendar.current.component(.year, from: Date())
    if Int(parts[0]) == currentYear {
        return "\(m)月"
    }
    return "\(parts[0].suffix(2))/\(m)"
}

func monthlyStats(_ rides: [Ride], limit: Int = 12) -> [MonthStat] {
    var grouped: [String: [Ride]] = [:]
    for ride in rides where ride.date.count >= 7 {
        grouped[String(ride.date.prefix(7)), default: []].append(ride)
    }
    return grouped.keys.sorted().suffix(limit).map { key in
        let rs = grouped[key] ?? []
        return MonthStat(
            key: key,
            label: monthLabel(key),
            distance: rs.reduce(0) { $0 + $1.distanceKm },
            avgSpeed: rs.movingAverage,
            count: rs.count
        )
    }
}

private enum MonthlyChartMetric: String, CaseIterable, Identifiable {
    case distance = "里程"
    case avgSpeed = "均速"
    case count = "次数"

    var id: String { rawValue }

    var chartTitle: String {
        "月度\(rawValue)"
    }

    var unit: String {
        switch self {
        case .distance: return "km"
        case .avgSpeed: return "km/h"
        case .count: return "次"
        }
    }

    var emptyMessage: String {
        switch self {
        case .distance: return "暂无里程数据"
        case .avgSpeed: return "暂无均速数据"
        case .count: return "暂无次数数据"
        }
    }

    func value(from stat: MonthStat) -> Double {
        switch self {
        case .distance: return stat.distance
        case .avgSpeed: return stat.avgSpeed
        case .count: return Double(stat.count)
        }
    }

    func formatValue(_ value: Double) -> String {
        switch self {
        case .distance, .avgSpeed: return String(format: "%.1f %@", value, unit)
        case .count: return "\(Int(value.rounded())) \(unit)"
        }
    }

    var peakPrefix: String {
        switch self {
        case .distance: return "峰值"
        case .avgSpeed: return "最高"
        case .count: return "最多"
        }
    }
}

struct MonthlyChartView: View {
    private static let chartHeight: CGFloat = 200
    private static let lineWidth: CGFloat = 2
    private static let standardPointSize: CGFloat = 22
    private static let peakPointSize: CGFloat = 52

    var rides: [Ride]
    @State private var metric: MonthlyChartMetric = .distance

    var months: [MonthStat] { monthlyStats(rides) }

    /// Months plotted for the active metric (excludes zero avgSpeed entries so the speed line never drops to 0).
    private var chartMonths: [MonthStat] {
        switch metric {
        case .avgSpeed:
            return months.filter { $0.avgSpeed > 0 }
        case .distance, .count:
            return months
        }
    }

    /// Peak month for the active metric; breaks ties in favor of the latest month.
    private var peakMonth: MonthStat? {
        chartMonths
            .filter { metric.value(from: $0) > 0 }
            .max { lhs, rhs in
                let lv = metric.value(from: lhs)
                let rv = metric.value(from: rhs)
                if lv == rv { return lhs.key < rhs.key }
                return lv < rv
            }
    }

    var body: some View {
        if !months.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: AppSpace.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(metric.chartTitle)
                            .font(.sectionTitle)
                            .foregroundStyle(AppTheme.text)
                        if let peak = peakMonth {
                            Text("\(metric.peakPrefix) \(peak.label) · \(metric.formatValue(metric.value(from: peak)))")
                                .font(.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .monospacedDigit()
                        }
                    }

                    Spacer()

                    Picker("月度指标", selection: $metric) {
                        ForEach(MonthlyChartMetric.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel("切换月度统计指标")
                }

                if chartMonths.isEmpty {
                    ContentUnavailableView(
                        metric.emptyMessage,
                        systemImage: metric == .avgSpeed ? "chart.xyaxis.line" : "chart.bar"
                    )
                    .frame(maxWidth: .infinity, minHeight: Self.chartHeight)
                } else {
                    chartContent
                        .frame(height: Self.chartHeight)
                }
            }
            .padding(AppSpace.lg)
            .cardStyle()
        }
    }

    @ViewBuilder
    private var chartContent: some View {
        switch metric {
        case .distance:
            barChart(yLabel: "里程")
        case .count:
            barChart(yLabel: "次数")
        case .avgSpeed:
            speedLineChart
        }
    }

    private func barChart(yLabel: String) -> some View {
        let peakKey = peakMonth?.key
        return Chart(chartMonths) { m in
            let isPeak = m.key == peakKey
            BarMark(
                x: .value("月份", m.label),
                y: .value(yLabel, metric.value(from: m))
            )
            .foregroundStyle(isPeak ? AppTheme.primary : AppTheme.chartMutedBar)
            .cornerRadius(AppRadius.tag)
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(AppTheme.chartGridLine)
                AxisValueLabel()
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }

    private var speedLineChart: some View {
        let peakKey = peakMonth?.key
        return Chart(chartMonths) { m in
            let isPeak = m.key == peakKey
            LineMark(
                x: .value("月份", m.label),
                y: .value("均速", m.avgSpeed)
            )
            .foregroundStyle(AppTheme.primary)
            .interpolationMethod(.monotone)
            .lineStyle(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))

            PointMark(
                x: .value("月份", m.label),
                y: .value("均速", m.avgSpeed)
            )
            .foregroundStyle(isPeak ? AppTheme.primary : AppTheme.primary.opacity(0.65))
            .symbolSize(isPeak ? Self.peakPointSize : Self.standardPointSize)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(AppTheme.chartGridLine)
                AxisValueLabel()
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }
        }
    }
}
