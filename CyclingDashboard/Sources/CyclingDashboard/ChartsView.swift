import SwiftUI
import Charts

struct ChartsView: View {
    let ride: Ride
    @Binding var selectedTrackIndex: Int?
    private let dists: [Double]
    private let data: [ChartPoint]

    init(ride: Ride, selectedTrackIndex: Binding<Int?> = .constant(nil)) {
        self.ride = ride
        self._selectedTrackIndex = selectedTrackIndex
        let distances = cumulativeDistances(ride.trackPoints)
        dists = distances
        let count = ride.trackPoints.count
        let sampleCount = min(count, 120)
        var hrSegment = 0
        var cadenceSegment = 0
        let segments = ride.trackPoints.map { point in
            if point.hr <= 0 { hrSegment += 1 }
            if point.cadence == nil { cadenceSegment += 1 }
            return (hr: hrSegment, cadence: cadenceSegment)
        }
        data = (0..<sampleCount).map { sample in
            let i = sampleCount > 1
                ? Int((Double(sample) * Double(count - 1) / Double(sampleCount - 1)).rounded())
                : 0
            let pt = ride.trackPoints[i]
            return ChartPoint(index: i, distance: distances[i], speed: pt.speed,
                              hr: pt.hr, alt: pt.alt, cadence: pt.cadence,
                              hrSegment: segments[i].hr, cadenceSegment: segments[i].cadence)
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
            HStack {
                Text("趋势").font(.sectionTitle).foregroundStyle(AppTheme.text)
                Spacer()
                Text(selectedTrackIndex.flatMap { dists[safe: $0] }.map {
                    String(format: "%.2f km", $0)
                } ?? "悬停查看")
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)
            }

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
            HStack {
                Text(title)
                Spacer()
                Text(selectedValue(title: title)).monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            Chart {
                ForEach(data) { pt in
                    if let value = valueAt(pt, title: title) {
                        LineMark(
                            x: .value("距离", pt.distance),
                            y: .value(title, value),
                            series: .value("连续片段", title == "心率" ? pt.hrSegment : title == "踏频" ? pt.cadenceSegment : 0)
                        )
                        .foregroundStyle(color)
                        .interpolationMethod(.linear)
                    }
                }
                if let index = selectedTrackIndex, let distance = dists[safe: index] {
                    RuleMark(x: .value("当前位置", distance))
                        .foregroundStyle(AppTheme.text)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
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
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { axisValue in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(AppTheme.border)
                    AxisValueLabel {
                        if let number = axisValue.as(Double.self) {
                            Text(number, format: .number.precision(.fractionLength(0)))
                                .frame(width: 42, alignment: .trailing)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Color.clear
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                selectTrack(at: location, proxy: proxy, geometry: geometry)
                            case .ended: selectedTrackIndex = nil
                            }
                        }
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            selectTrack(at: value.location, proxy: proxy, geometry: geometry)
                        })
                }
            }
            .frame(height: 100)
        }
    }

    func selectTrack(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let anchor = proxy.plotFrame else { return }
        let frame = geometry[anchor]
        guard frame.contains(location),
              let distance: Double = proxy.value(atX: location.x - frame.minX) else {
            selectedTrackIndex = nil
            return
        }
        selectedTrackIndex = nearestTrackIndex(to: distance, distances: dists)
    }

    func selectedValue(title: String) -> String {
        guard let index = selectedTrackIndex, let point = ride.trackPoints[safe: index] else { return "" }
        switch title {
        case "心率": return point.hr > 0 ? String(format: "%.0f bpm", point.hr) : "无数据"
        case "速度": return String(format: "%.1f km/h", point.speed)
        case "海拔": return String(format: "%.0f m", point.alt)
        case "踏频": return point.cadence.map { String(format: "%.0f rpm", $0) } ?? "无数据"
        default: return ""
        }
    }

    func valueAt(_ pt: ChartPoint, title: String) -> Double? {
        switch title {
        case "心率": return pt.hr > 0 ? pt.hr : nil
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
    var cadence: Double?
    var hrSegment: Int
    var cadenceSegment: Int
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
