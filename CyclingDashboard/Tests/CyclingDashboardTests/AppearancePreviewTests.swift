import SwiftUI
import MapKit
import XCTest
@testable import CyclingDashboard

final class AppearancePreviewTests: XCTestCase {
    @MainActor
    func testRender() async throws {
        guard let path = ProcessInfo.processInfo.environment["CYCLING_PREVIEW_DIR"] else {
            throw XCTSkip("Set CYCLING_PREVIEW_DIR to render local UI fixtures")
        }
        _ = NSApplication.shared

        let defaults = UserDefaults.standard
        let oldAppearance = defaults.object(forKey: "appearance")
        let oldDarkMode = defaults.object(forKey: "darkMode")
        let oldShowReminders = defaults.object(forKey: "showMaintenanceReminders")
        let oldDailyKm = defaults.object(forKey: "dailyKm")
        defer {
            if let oldAppearance { defaults.set(oldAppearance, forKey: "appearance") }
            else { defaults.removeObject(forKey: "appearance") }
            if let oldDarkMode { defaults.set(oldDarkMode, forKey: "darkMode") }
            else { defaults.removeObject(forKey: "darkMode") }
            if let oldShowReminders { defaults.set(oldShowReminders, forKey: "showMaintenanceReminders") }
            else { defaults.removeObject(forKey: "showMaintenanceReminders") }
            if let oldDailyKm { defaults.set(oldDailyKm, forKey: "dailyKm") }
            else { defaults.removeObject(forKey: "dailyKm") }
        }
        defaults.set(AppearancePreference.light.rawValue, forKey: "appearance")
        defaults.set(false, forKey: "darkMode")
        defaults.set(true, forKey: "showMaintenanceReminders")
        defaults.set(4.0, forKey: "dailyKm")

        let store = Self.makePreviewStore()

        let outDir = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        func capture<V: View>(_ view: V, _ name: String, settle: TimeInterval = 0.45) throws {
            let host = NSHostingView(
                rootView: view
                    .environment(\.colorScheme, .light)
                    .tint(AppTheme.accentInk)
            )
            host.appearance = NSAppearance(named: .aqua)
            host.setFrameSize(host.fittingSize)
            let window = NSWindow(
                contentRect: host.bounds,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.appearance = NSAppearance(named: .aqua)
            window.backgroundColor = NSColor(AppTheme.background)
            window.contentView = host
            RunLoop.main.run(until: Date().addingTimeInterval(settle))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?
                .write(to: outDir.appendingPathComponent(name + ".png"))
        }

        // 1. overview.png — 完整 App 主窗口（侧栏 + 工具栏 + 地图 + 统计卡 + 月度图表 + 最近骑行）
        let overviewRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 30.255, longitude: 120.145),
            span: MKCoordinateSpan(latitudeDelta: 0.085, longitudeDelta: 0.095)
        )
        let overviewContent = VStack(spacing: 20) {
            OverviewMap(
                selectedRoute: .constant(nil),
                camera: .constant(.region(overviewRegion)),
                mapStyle: .constant(.muted),
                selectedRides: store.rides
            )
            StatsSection(rides: store.rides, route: nil, month: .constant(nil))
            MonthlyChartView(rides: store.rides)
            RecentRidesSection(
                rides: store.rides,
                route: nil,
                showAllRides: .constant(false),
                selectedRide: .constant(nil)
            )
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .top)
        .background(AppTheme.background)

        let overviewWindow = PreviewWindowShell(page: nil, title: "Cycling Catalog") {
            overviewContent
        }
        .frame(width: 1280)
        .environment(store)
        try capture(overviewWindow, "overview", settle: 1.0)

        // 2. calendar.png — 完整 App 窗口切到「骑行日历」页
        let calendarWindow = PreviewWindowShell(page: .calendar, title: VehiclePage.calendar.rawValue) {
            CommuteCalendar()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(AppTheme.background)
        }
        .frame(width: 1280, height: 820)
        .environment(store)
        try capture(calendarWindow, "calendar")

        // 3. bike.png — 完整 App 窗口切到「我的单车」页
        let bikeWindow = PreviewWindowShell(page: .bike, title: VehiclePage.bike.rawValue) {
            BikeView(onRecord: {})
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(AppTheme.background)
        }
        .frame(width: 1280, height: 820)
        .environment(store)
        try capture(bikeWindow, "bike")

        // 4. preferences.png — 完整设置窗口（带标题栏装饰）
        let settingsWindow = VStack(spacing: 0) {
            PreviewTitleBar(title: "设置")
            Divider()
            SettingsView()
        }
        .background(AppTheme.background)
        .environment(store)
        try capture(settingsWindow, "preferences")
    }

    /// 构造完全虚构的示例数据，不读取任何磁盘文件或真实骑行记录。
    @MainActor
    private static func makePreviewStore() -> DataStore {
        let store = DataStore()

        let loopA = makeLoopTrack(centerLat: 30.252, centerLng: 120.138, latRadius: 0.018, lngRadius: 0.022, count: 36)
        let loopB = makeLoopTrack(centerLat: 30.266, centerLng: 120.160, latRadius: 0.012, lngRadius: 0.017, count: 32)
        let lineC = makeArcTrack(startLat: 30.232, startLng: 120.118, endLat: 30.282, endLng: 120.172, count: 28)

        let specs: [(id: String, route: String, date: String, start: String, end: String, dist: Double, speed: Double, hr: Double, elev: Double, track: [TrackPoint])] = [
            ("demo-01", "湖畔晨骑环线", "2026-12-26", "07:20", "08:52", 38.4, 25.1, 142, 165, loopA),
            ("demo-02", "河岸绿道往返", "2026-12-19", "08:05", "09:21", 31.2, 24.6, 138, 120, lineC),
            ("demo-03", "林荫公园绕圈", "2026-12-12", "09:10", "10:18", 27.6, 24.3, 136, 95, loopB),
            ("demo-04", "湖畔晨骑环线", "2026-12-05", "07:30", "09:08", 41.8, 25.6, 144, 180, loopA),
            ("demo-05", "河岸绿道往返", "2026-11-28", "08:15", "09:33", 32.5, 25.0, 139, 130, lineC),
            ("demo-06", "湖畔晨骑环线", "2026-11-21", "07:40", "09:25", 44.2, 25.3, 143, 190, loopA),
            ("demo-07", "林荫公园绕圈", "2026-11-14", "15:00", "16:12", 29.4, 24.5, 135, 105, loopB),
            ("demo-08", "河岸绿道往返", "2026-11-07", "08:00", "09:10", 28.8, 24.7, 137, 110, lineC),
            ("demo-09", "湖畔晨骑环线", "2026-10-24", "07:15", "09:10", 51.6, 26.8, 149, 240, loopA),
            ("demo-10", "林荫公园绕圈", "2026-10-18", "08:20", "09:38", 33.0, 25.4, 141, 115, loopB),
            ("demo-11", "河岸绿道往返", "2026-10-10", "07:50", "09:14", 35.7, 25.5, 140, 145, lineC),
            ("demo-12", "湖畔晨骑环线", "2026-09-26", "07:30", "09:00", 37.2, 24.8, 139, 155, loopA),
            ("demo-13", "林荫公园绕圈", "2026-09-13", "08:10", "09:16", 26.4, 24.0, 134, 88, loopB),
            ("demo-14", "河岸绿道往返", "2026-08-22", "07:00", "08:30", 36.8, 24.5, 138, 150, lineC),
            ("demo-15", "湖畔晨骑环线", "2026-07-19", "06:45", "08:05", 30.6, 23.0, 133, 128, loopA)
        ]

        store.rides = specs.map { item in
            var ride = makeRide(
                id: item.id,
                route: item.route,
                date: item.date,
                distanceKm: item.dist,
                avgSpeedKmh: item.speed,
                avgHr: item.hr,
                elevGainM: item.elev,
                numLaps: item.route.contains("绕圈") ? 3 : 0,
                trackPoints: item.track
            )
            ride.startTime = item.start
            ride.endTime = item.end
            ride.movingTimeMin = (item.dist / item.speed) * 60
            ride.calories = (item.dist * 28).rounded()
            return ride
        }

        let cal = Calendar.current
        let now = Date()
        store.commutes = [2, 3, 5, 8, 9, 10, 14, 15, 16, 21, 22, 23].compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: now),
                  let timed = cal.date(bySettingHour: 8, minute: 35, second: 0, of: day) else { return nil }
            return Commute(date: timed, km: offset % 3 == 0 ? 6.0 : 4.0)
        }

        var rules = MaintenanceData.defaults(totalDistanceKm: store.totalDistanceKm, totalRideHours: store.totalRideHours).rules
        let serviceDate1 = cal.date(byAdding: .day, value: -18, to: now) ?? now
        let serviceDate2 = cal.date(byAdding: .day, value: -56, to: now) ?? now
        let totals1 = store.rideTotals(at: serviceDate1)
        let totals2 = store.rideTotals(at: serviceDate2)

        if !rules.isEmpty {
            // 日常自维护设为接近到期，体现进度条与剩余提示
            rules[0].hasRecordedCompletion = true
            rules[0].lastCompletedAt = serviceDate1
            rules[0].lastCompletedDistanceKm = totals1.distanceKm
            rules[0].lastCompletedHours = totals1.rideHours
        }
        if rules.count > 1 {
            rules[1].hasRecordedCompletion = true
            rules[1].lastCompletedAt = serviceDate2
            rules[1].lastCompletedDistanceKm = totals2.distanceKm
            rules[1].lastCompletedHours = totals2.rideHours
        }
        store.maintenanceRules = rules
        store.history = [
            ServiceEntry(ruleID: rules.first?.id ?? "daily", title: rules.first?.title ?? "日常自维护", date: serviceDate1),
            ServiceEntry(ruleID: rules.count > 1 ? rules[1].id : "minor", title: rules.count > 1 ? rules[1].title : "小保养（车店周期服务）", date: serviceDate2)
        ]

        return store
    }

    private static func makeLoopTrack(centerLat: Double, centerLng: Double, latRadius: Double, lngRadius: Double, count: Int) -> [TrackPoint] {
        (0...count).map { i in
            let theta = (Double(i) / Double(count)) * 2 * .pi
            let wobble = 1.0 + 0.12 * sin(theta * 3)
            let lat = centerLat + sin(theta) * latRadius * wobble
            let lng = centerLng + cos(theta) * lngRadius * wobble
            return TrackPoint(lat: lat, lng: lng, speed: 25.0, hr: 140, alt: 40 + 20 * sin(theta))
        }
    }

    private static func makeArcTrack(startLat: Double, startLng: Double, endLat: Double, endLng: Double, count: Int) -> [TrackPoint] {
        (0...count).map { i in
            let t = Double(i) / Double(count)
            let bend = sin(t * .pi) * 0.012
            let lat = startLat + (endLat - startLat) * t + bend
            let lng = startLng + (endLng - startLng) * t - bend * 0.6
            return TrackPoint(lat: lat, lng: lng, speed: 24.5, hr: 138, alt: 35 + 30 * sin(t * .pi))
        }
    }
}

private struct PreviewWindowShell<Content: View>: View {
    let page: VehiclePage?
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            PreviewToolbar(title: title, showActions: page == nil)
            Divider()
            HStack(spacing: 0) {
                SidebarView(selectedRide: .constant(nil), page: .constant(page), onOverview: {})
                    .frame(width: 238)
                    .frame(maxHeight: .infinity)
                    .background(AppTheme.background)
                Divider()
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .background(AppTheme.background)
    }
}

private struct PreviewToolbar: View {
    let title: String
    let showActions: Bool

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                TrafficLights()
                Spacer()
                Image(systemName: "sidebar.left")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppTheme.textMuted)
            }
            .padding(.horizontal, 14)
            .frame(width: 238)

            Divider().frame(height: 22)

            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppTheme.text)
                Spacer()
                if showActions {
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles")
                        Image(systemName: "plus")
                        Image(systemName: "gearshape")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppTheme.textMuted)
                }
            }
            .padding(.horizontal, 18)
        }
        .frame(height: 46)
        .background(AppTheme.surface)
    }
}

private struct PreviewTitleBar: View {
    let title: String

    var body: some View {
        ZStack {
            HStack {
                TrafficLights()
                Spacer()
            }
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AppTheme.text)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(AppTheme.surface)
    }
}

private struct TrafficLights: View {
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Color(hex: "#FF5F57")).frame(width: 12, height: 12)
            Circle().fill(Color(hex: "#FEBC2E")).frame(width: 12, height: 12)
            Circle().fill(Color(hex: "#28C840")).frame(width: 12, height: 12)
        }
    }
}
