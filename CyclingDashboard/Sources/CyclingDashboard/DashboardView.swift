import SwiftUI
import MapKit

struct DashboardView: View {
    @Environment(DataStore.self) var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("appearance") private var appearanceRaw = AppearancePreference.system.rawValue
    @State private var selectedRoute: String? = nil
    @State private var selectedRide: Ride? = nil
    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion())
    @State private var importRequest: ImportRequest?
    @State private var showMaintenanceRecord = false
    @State private var showAllRides = false
    @State private var statsMonth: String? = nil
    @State private var mapStyle: MapStyleType = .muted
    @State private var isDropTargeted = false
    @State private var showAIPanel = false
    @State private var page: VehiclePage?
    @State private var pinned = false
    @State private var sessions = AnalysisSessions()
    @State private var aiPrimaryRide: Ride? = nil

    var selectedRides: [Ride] {
        if let route = selectedRoute {
            return store.ridesByRoute[route] ?? []
        }
        return store.rides
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                NavigationSplitView {
                    SidebarView(selectedRide: $selectedRide, page: $page) {
                        page = nil
                        selectedRide = nil
                        selectedRoute = nil
                    }
                } detail: {
                if let page {
                    ScrollView {
                        if page == .calendar { CommuteCalendar() }
                        else { BikeView { showMaintenanceRecord = true } }
                    }
                    .background(AppTheme.background.ignoresSafeArea())
                    .navigationTitle(page.rawValue)
                } else if let ride = selectedRide {
                    NavigationStack {
                        RideDetailView(
                            ride: ride,
                            onDelete: {
                                selectedRide = nil
                                if let route = selectedRoute,
                                   store.ridesByRoute[route]?.isEmpty != false {
                                    selectedRoute = nil
                                }
                            },
                            onRouteRenamed: { oldRoute, newRoute in
                                selectedRide?.route = newRoute
                                if selectedRoute == oldRoute {
                                    selectedRoute = newRoute
                                }
                            },
                            onAnalyze: { ride in
                                openAIPanel(for: ride)
                            }
                        )
                            .id(ride.id)
                            .toolbar {
                                ToolbarItem(placement: .navigation) {
                                    Button { selectedRide = nil } label: {
                                        Label("返回总览", systemImage: "chevron.left").labelStyle(.iconOnly)
                                    }
                                    .help("返回骑行总览")
                                }
                            }
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 20) {
                            OverviewMap(selectedRoute: $selectedRoute, camera: $camera, mapStyle: $mapStyle, selectedRides: selectedRides)
                            StatsSection(rides: selectedRides, route: selectedRoute, month: $statsMonth)
                            if selectedRoute != nil {
                                RouteTrendChart(rides: selectedRides)
                            } else {
                                MonthlyChartView(rides: selectedRides)
                            }
                            RecentRidesSection(rides: selectedRides, route: selectedRoute, showAllRides: $showAllRides, selectedRide: $selectedRide)
                        }
                        .padding(20)
                        .id(appearanceRaw)
                    }
                    .background(AppTheme.background.ignoresSafeArea())
                    .toolbar {
                        ToolbarItemGroup(placement: .primaryAction) {
                            Button {
                                openAIPanel(for: nil)
                            } label: {
                                Label("AI 分析", systemImage: "sparkles").labelStyle(.iconOnly)
                            }
                            .help("打开 AI 分析")
                            Menu {
                                Button {
                                    importRequest = ImportRequest()
                                } label: {
                                    Label("导入 FIT 文件", systemImage: "figure.outdoor.cycle")
                                }
                                Button {
                                    showMaintenanceRecord = true
                                } label: {
                                    Label("记录保养", systemImage: "wrench.and.screwdriver.fill")
                                }
                            } label: {
                                Label("添加", systemImage: "plus").labelStyle(.iconOnly)
                            }
                            .help("导入骑行或记录保养")
                            SettingsLink {
                                Label("设置", systemImage: "gearshape").labelStyle(.iconOnly)
                            }
                            .help("打开设置（⌘ ,）")
                        }
                    }
                }
                }
                .navigationSplitViewStyle(.balanced)

            }
            .inspector(isPresented: $showAIPanel) {
                AIAnalysisView(primaryRide: $aiPrimaryRide, pinned: $pinned, sessions: sessions) {
                    showAIPanel = false
                }
                .inspectorColumnWidth(min: 326, ideal: 370, max: 520)
            }
        }
        .tint(AppTheme.accentInk)
        .preferredColorScheme(currentAppearance.colorScheme)
        .onChange(of: pinned) { _, fixed in
            if !fixed, let selectedRide { aiPrimaryRide = selectedRide }
        }
        .onChange(of: selectedRide?.id) { _, _ in
            if showAIPanel && !pinned { aiPrimaryRide = selectedRide }
        }
        .onChange(of: page) { _, new in
            if new != nil { showAIPanel = false }
        }
        .alert("数据文件异常", isPresented: Binding(get: { store.fileError != nil }, set: { if !$0 { store.fileError = nil } })) {
            Button("知道了") { store.fileError = nil }
        } message: { Text(store.fileError ?? "") }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: showAIPanel)
        .dropDestination(for: URL.self) { urls, _ in
            guard let fitFile = urls.first(where: isFitFile) else { return false }
            importRequest = ImportRequest(file: fitFile)
            return true
        } isTargeted: { targeted in
            withAnimation(.easeInOut(duration: 0.15)) {
                isDropTargeted = targeted
            }
        }
        .overlay {
            if isDropTargeted {
                ZStack {
                    AppTheme.primary.opacity(0.12)
                        .ignoresSafeArea()

                    VStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 34, weight: .semibold))
                        Text("松开以导入 FIT 文件")
                            .font(.sectionTitle)
                    }
                    .foregroundStyle(AppTheme.primary)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 22)
                    .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(AppTheme.primary, style: StrokeStyle(lineWidth: 2, dash: [7]))
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .onAppear {
            applyAppearance()
            store.load()
            camera = cameraPosition(for: selectedRoute, store: store)
        }
        .onChange(of: appearanceRaw) { _, _ in applyAppearance() }
        .onChange(of: selectedRoute) { _, new in
            statsMonth = nil
            if selectedRide?.route != new {
                selectedRide = nil
            }
            withAnimation(.easeInOut(duration: 0.4)) {
                camera = cameraPosition(for: new, store: store)
            }
        }
        .onChange(of: store.loadRevision) { _, _ in
            page = nil
            sessions = AnalysisSessions()
            pinned = false
            selectedRide = nil
            aiPrimaryRide = nil
            showAIPanel = false
            selectedRoute = nil
            statsMonth = nil
            camera = cameraPosition(for: nil, store: store)
        }
        .onChange(of: store.rides.map(\.id)) { _, ids in
            if let ride = selectedRide, !ids.contains(ride.id) { selectedRide = nil }
            if let route = selectedRoute, !store.routes.contains(route) { selectedRoute = nil }

            camera = cameraPosition(for: selectedRoute, store: store)
        }
        .onReceive(NotificationCenter.default.publisher(for: .importFit)) { _ in
            importRequest = ImportRequest()
        }
        .onReceive(NotificationCenter.default.publisher(for: .selectProjectRoot)) { _ in
            selectProjectRoot()
        }
        .sheet(item: $importRequest) { request in
            ImportView(initialFile: request.file)
                .id(request.id)
        }
        .sheet(isPresented: $showMaintenanceRecord) {
            MaintenanceRecordView()
        }
        .sheet(isPresented: $showAllRides) {
            RidesListSheet(rides: selectedRides, route: selectedRoute)
        }
    }

    func applyAppearance() {
        switch currentAppearance {
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .system:
            NSApp?.appearance = nil
            UserDefaults.standard.set(NSApp?.effectiveAppearance.name == .darkAqua, forKey: "darkMode")
        }
    }

    var currentAppearance: AppearancePreference {
        AppearancePreference(rawValue: appearanceRaw) ?? .system
    }

    func isFitFile(_ url: URL) -> Bool {
        url.pathExtension.caseInsensitiveCompare("fit") == .orderedSame
    }

    func selectProjectRoot() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.title = "选择项目文件夹"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.setProjectRoot(url: url)
        camera = cameraPosition(for: selectedRoute, store: store)
    }

    func openAIPanel(for ride: Ride?) {
        if let ride {
            pinned = false
            aiPrimaryRide = ride
        }
        showAIPanel = true
    }

}

struct OverviewMap: View {
    @Environment(DataStore.self) private var store
    @Binding var selectedRoute: String?
    @Binding var camera: MapCameraPosition
    @Binding var mapStyle: MapStyleType
    let selectedRides: [Ride]

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpace.md) {
            HStack(alignment: .center, spacing: AppSpace.sm) {
                Image(systemName: "map.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.accentInk)
                    .frame(width: 28, height: 28)
                    .background(AppTheme.accentWash, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                Text(selectedRoute == nil ? "骑行总览" : mapTitle)
                    .font(.dashboardTitle)
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                Spacer()
                Text(mapSubtitle)
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.textMuted)
            }
            MapView(store: store, selectedRoute: selectedRoute, camera: $camera, mapStyle: $mapStyle)
                .frame(height: 366)
                .overlay(alignment: .topLeading) {
                    Menu {
                        Picker("路线", selection: $selectedRoute) {
                            Text("全部路线").tag(String?.none)
                            ForEach(store.routes, id: \.self) { route in
                                Text(route.isEmpty ? "未命名" : route).tag(Optional(route))
                            }
                        }.pickerStyle(.inline)
                    } label: {
                        Label(mapTitle, systemImage: "line.3.horizontal.decrease")
                            .font(.callout.weight(.semibold)).lineLimit(1)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 132, height: 31)
                    .padding(.horizontal, 10)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.10), radius: 4, y: 1.5)
                    .padding(AppSpace.md).help("筛选路线和统计")
                }
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.stat, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppRadius.stat, style: .continuous)
                        .stroke(AppTheme.hairline, lineWidth: 1)
                )
        }
    }

    var mapTitle: String {
        guard let selectedRoute else { return "全部路线" }
        return selectedRoute.isEmpty ? "未命名" : selectedRoute
    }

    var mapSubtitle: String {
        "\(selectedRides.count) 次骑行 · \(String(format: "%.1f", selectedRides.reduce(0) { $0 + $1.distanceKm })) km"
    }
}

private struct ImportRequest: Identifiable {
    let id = UUID()
    var file: URL? = nil
}
