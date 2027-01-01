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
        let store = DataStore()
        store.rides = (1...8).map { makeRide(id: String($0), date: "2026-09-0\($0)", distanceKm: Double(21 + $0)) }
        store.maintenanceRules = MaintenanceData.defaults(totalDistanceKm: 0, totalRideHours: 0).rules
        store.commutes = [Commute(date: Date().addingTimeInterval(-86400), km: 3.8)]
        let preview = HStack(spacing: 0) {
            SidebarView(selectedRide: .constant(nil), page: .constant(.calendar), onOverview: {}).frame(width: 235)
            Divider()
            VStack {
                StatsSection(rides: store.rides, route: nil, month: .constant(nil)).padding(.horizontal, 24)
                CommuteCalendar()
            }.frame(width: 805).background(AppTheme.background)
        }.frame(height: 970).background(AppTheme.background).environment(store).tint(AppTheme.accentInk)
        func capture<V: View>(_ view: V, _ name: String) throws {
            let appearanceName: NSAppearance.Name = AppTheme.isDark ? .darkAqua : .aqua
            let host = NSHostingView(rootView: view.environment(\.colorScheme, AppTheme.isDark ? .dark : .light).tint(AppTheme.accentInk))
            host.appearance = NSAppearance(named: appearanceName)
            host.setFrameSize(host.fittingSize)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearanceName)
            window.backgroundColor = NSColor(AppTheme.background)
            window.contentView = host
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
        }
        try capture(preview, "calendar")
        let overview = VStack(spacing: 20) {
            OverviewMap(selectedRoute: .constant(nil), camera: .constant(.region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 39.95, longitude: 116.4),
                span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
            ))), mapStyle: .constant(.muted), selectedRides: store.rides)
            StatsSection(rides: store.rides, route: nil, month: .constant(nil))
        }.padding(20).frame(width: 510).background(AppTheme.background).environment(store)
        try capture(overview, "compact")
        try capture(BikeView(onRecord: {}).frame(width: 720).padding().background(AppTheme.background).environment(store), "bike")
        try capture(SettingsView().environment(store), "preferences")
    }
}
