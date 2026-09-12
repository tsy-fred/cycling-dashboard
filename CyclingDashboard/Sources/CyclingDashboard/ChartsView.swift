import SwiftUI
import Charts

struct ChartsView: View {
    let ride: Ride
    private let dists: [Double]
    private let data: [ChartPoint]

    init(ride: Ride) {
        self.ride = ride
        let distances = cumulativeDistances(ride.trackPoints)
        dists = distances
        let count = ride.trackPoints.count
        let sampleCount = min(count, 120)
        data = (0..<sampleCount).map { sample in
            let i = sampleCount > 1
                ? Int((Double(sample) * Double(count - 1) / Double(sampleCount - 1)).rounded())
                : 0
            let pt = ride.trackPoints[i]
            return ChartPoint(index: i, distance: distances[i], speed: pt.speed,
                              hr: pt.hr, alt: pt.alt, cadence: pt.cadence ?? 0)
        }
    }

    // 圈边界仍按轨迹索引估算，距离直接取完整轨迹，避免抽样偏移。
    var lapBoundaryDists: [Double] {
        guard let seg = ride.loopSegment, seg.laps > 1,
              !ride.trackPoints.isEmpty else { return [] }
        let lapLen = Double(seg.endIdx - seg.startIdx) / Double(seg.laps)
        var out: [Double] = []
        for k in 1..<seg.laps {
            let origIdx = seg.startIdx + Int((Double(k) * lapLen).rounded())
            let i = min(max(0, origIdx), dists.count - 1)
            out.append(dists[i])
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("趋势")
                .font(.sectionTitle)
                .foregroundStyle(AppTheme.text)

            VStack(spacing: 16) {
                miniChart(title: "心率", color: .pink)
                miniChart(title: "速度", color: AppTheme.accentBlue)
                miniChart(title: "海拔", color: AppTheme.success)
                if ride.hasCadence {
                    miniChart(title: "踏频", color: AppTheme.secondary)
                }
            }
        }
        .padding(16)
        .cardStyle()
    }

    func miniChart(title: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
            Chart {
                ForEach(data) { pt in
                    LineMark(
                        x: .value("距离", pt.distance),
                        y: .value(title, valueAt(pt, title: title))
                    )
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)
                }
                ForEach(lapBoundaryDists, id: \.self) { d in
                    RuleMark(x: .value("圈", d))
                        .foregroundStyle(AppTheme.textMuted.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .chartXScale(domain: 0...max(dists.last ?? 0, 0.001))
            .chartXAxisLabel("距离（km）")
            .chartXAxis {
                AxisMarks(position: .bottom, values: .automatic) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(AppTheme.border)
                    AxisTick(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(AppTheme.textMuted)
                    AxisValueLabel()
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(AppTheme.border)
                    AxisValueLabel()
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .frame(height: 80)
        }
    }

    func valueAt(_ pt: ChartPoint, title: String) -> Double {
        switch title {
        case "心率": return pt.hr
        case "速度": return pt.speed
        case "海拔": return pt.alt
        case "踏频": return pt.cadence
        default: return 0
        }
    }
}

struct ChartPoint: Identifiable {
    var id: Int { index }
    var index: Int
    var distance: Double
    var speed: Double
    var hr: Double
    var alt: Double
    var cadence: Double
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
