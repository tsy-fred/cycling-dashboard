import SwiftUI
import AppKit

struct RideDetailView: View {
    @Environment(DataStore.self) var store
    @State var ride: Ride
    var onDelete: (() -> Void)?
    var onRouteRenamed: ((_ oldRoute: String, _ newRoute: String) -> Void)?
    var onAnalyze: ((Ride) -> Void)?
    @Environment(\.dismiss) var dismiss
    @State private var selectedTrackIndex: Int?
    @State private var showShare = false
    @State private var showDeleteConfirm = false
    @State private var showRename = false
    @State private var showSegmentEditor = false
    @State private var newRouteName = ""
    @State private var noteToDelete: RideAINote?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20, pinnedViews: [.sectionHeaders]) {
                header
                if !savedAINotes.isEmpty {
                    aiNotesSection
                }
                statsGrid
                hrZonesView
                Section {
                    ChartsView(ride: ride, selectedTrackIndex: $selectedTrackIndex)
                } header: {
                    VStack(spacing: 6) {
                        RideMapView(ride: ride, selectedTrackIndex: selectedTrackIndex)
                            .frame(height: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        Text("滚轮滚动页面 · 拖动浏览地图 · 悬停曲线查看骑行位置")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .padding(.bottom, 8)
                    .background(AppTheme.background)
                }
            }
            .padding(20)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle(ride.route.isEmpty ? "骑行详情" : ride.route)
        .onChange(of: store.rides.first(where: { $0.id == ride.id })) { _, updated in
            if let updated { ride = updated; selectedTrackIndex = nil }
            else if let onDelete { onDelete() }
            else { dismiss() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let onAnalyze {
                    Button { onAnalyze(ride) } label: {
                        Label("AI 分析", systemImage: "sparkles").labelStyle(.iconOnly)
                    }
                    .help("分析这次骑行")
                }
                Button { showShare = true } label: {
                    Label("分享", systemImage: "square.and.arrow.up").labelStyle(.iconOnly)
                }
                .help("生成骑行分享图片")
                Menu {
                    Button { showSegmentEditor = true } label: {
                        Label("编辑绕圈", systemImage: "arrow.triangle.2.circlepath")
                    }
                    Button {
                        newRouteName = ride.route
                        showRename = true
                    } label: {
                        Label("修改路线名称", systemImage: "pencil")
                    }
                    Divider()
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("删除这次骑行…", systemImage: "trash")
                    }
                } label: {
                    Label("更多操作", systemImage: "ellipsis").labelStyle(.iconOnly)
                }
                .menuIndicator(.hidden)
                .help("编辑绕圈、改名或删除骑行")
                SettingsLink { Label("设置", systemImage: "gearshape").labelStyle(.iconOnly) }
                    .help("打开设置（⌘ ,）")
            }
        }
        .sheet(isPresented: $showShare) {
            ShareImageView(ride: ride)
        }
        .sheet(isPresented: $showSegmentEditor) {
            LoopSegmentEditor(ride: ride) { seg in
                store.updateLoopSegment(id: ride.id, segment: seg)
                ride.loopSegment = seg
                ride.manualLaps = seg.laps
            }
        }
        .alert("重命名路线", isPresented: $showRename) {
            TextField("路线名称", text: $newRouteName)
            Button("取消", role: .cancel) {}
            Button("保存") {
                let name = newRouteName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let oldRoute = ride.route
                store.updateRideRoute(id: ride.id, route: name)
                ride.route = name
                onRouteRenamed?(oldRoute, name)
            }
        }
        .alert("删除这条骑行？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                store.deleteRide(id: ride.id)
                if let onDelete {
                    onDelete()
                } else {
                    dismiss()
                }
            }
        } message: {
            Text("\(ride.date) · \(ride.route.isEmpty ? "未命名" : ride.route)，将从 rides.json 移除")
        }
        .alert("删除这条 AI 笔记？", isPresented: Binding(
            get: { noteToDelete != nil },
            set: { if !$0 { noteToDelete = nil } }
        )) {
            Button("取消", role: .cancel) { noteToDelete = nil }
            Button("删除", role: .destructive) {
                if let noteToDelete {
                    store.removeAINote(rideID: ride.id, noteID: noteToDelete.id)
                }
                noteToDelete = nil
            }
        } message: {
            Text("笔记将从这条骑行记录中移除。")
        }
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ride.route.isEmpty ? "未命名" : ride.route)
                .font(.dashboardTitle)
                .foregroundStyle(AppTheme.text)
            HStack(spacing: 12) {
                Text(ride.date)
                    .foregroundStyle(AppTheme.textMuted)
                if let start = ride.startTime, let end = ride.endTime {
                    Text("\(start) - \(end)")
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .font(.subheadline)
        }
    }

    private var savedAINotes: [RideAINote] {
        store.rides.first(where: { $0.id == ride.id })?.aiNotes ?? ride.aiNotes
    }

    private var aiNotesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("AI 骑行笔记", systemImage: "bookmark.fill")
                    .font(.sectionTitle)
                    .foregroundStyle(AppTheme.text)
                Spacer()
                Text("\(savedAINotes.count) 条")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            ForEach(Array(savedAINotes.enumerated()), id: \.element.id) { index, note in
                VStack(alignment: .leading, spacing: 10) {
                    Text(note.content)
                        .foregroundStyle(AppTheme.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 12) {
                        Text(noteDate(note.createdAt))
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                        if !note.comparisonRideIDs.isEmpty {
                            Text("含 \(note.comparisonRideIDs.count) 条对比")
                                .font(.caption)
                                .foregroundStyle(AppTheme.secondary)
                        }
                        Spacer()
                        Button {
                            copyNote(note)
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        Button(role: .destructive) {
                            noteToDelete = note
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }
                .padding(12)
                .background(AppTheme.surfaceHover)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if index < savedAINotes.count - 1 { Divider() }
            }
        }
        .padding(16)
        .cardStyle()
    }

    private func copyNote(_ note: RideAINote) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(note.content, forType: .string)
    }

    private func noteDate(_ value: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: value) else { return value }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    var statsGrid: some View {
        let stats: [(String, String, String, Color)] = [
            ("距离", String(format: "%.1f", ride.distanceKm), "km", AppTheme.primary),
            ("用时", formatTime(ride.movingTimeMin), "", AppTheme.secondary),
            ("均速", String(format: "%.1f", ride.avgSpeedKmh), "km/h", AppTheme.accentBlue),
            ("极速", String(format: "%.1f", ride.maxSpeedKmh), "km/h", AppTheme.accentYellow),
            ("均心", String(format: "%.0f", ride.avgHr), "bpm", Color.pink),
            ("最高心", String(format: "%.0f", ride.maxHr), "bpm", AppTheme.danger),
            ("爬升", String(format: "%.0f", ride.elevGainM), "m", AppTheme.success),
            ("消耗", String(format: "%.0f", ride.calories), "kcal", AppTheme.danger),
        ]

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 12) {
            ForEach(stats, id: \.0) { item in
                StatBox(value: item.1, unit: item.2, label: item.0, icon: statIcon(for: item.0), color: item.3)
            }
        }
    }

    func statIcon(for label: String) -> String {
        switch label {
        case "距离": return "bicycle"
        case "用时": return "clock"
        case "均速": return "speedometer"
        case "极速": return "gauge.with.dots.needle.67percent"
        case "均心": return "heart"
        case "最高心": return "heart.fill"
        case "爬升": return "mountain.2"
        case "消耗": return "flame"
        default: return "star"
        }
    }

    var hrZonesView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("心率区间")
                .font(.sectionTitle)
                .foregroundStyle(AppTheme.text)
            ForEach(1..<6) { z in
                let pct = pctForZone(z)
                HStack {
                    Text(hrZoneLabel(zone: z))
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .frame(width: 70, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(AppTheme.border)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(hrZoneColor(zone: z))
                                .frame(width: max(0, geo.size.width * CGFloat(pct / 100)), height: 10)
                        }
                    }
                    .frame(height: 10)
                    Text(String(format: "%.1f%%", pct))
                        .frame(width: 50, alignment: .trailing)
                        .font(.caption)
                        .foregroundStyle(AppTheme.text)
                }
            }
        }
        .padding(16)
        .cardStyle()
    }

    func pctForZone(_ z: Int) -> Double {
        switch z {
        case 1: return ride.hrZones.zone1
        case 2: return ride.hrZones.zone2
        case 3: return ride.hrZones.zone3
        case 4: return ride.hrZones.zone4
        case 5: return ride.hrZones.zone5
        default: return 0
        }
    }
}
