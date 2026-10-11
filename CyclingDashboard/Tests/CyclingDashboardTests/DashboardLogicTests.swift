import XCTest
@testable import CyclingDashboard

final class DashboardLogicTests: XCTestCase {
    func testRouteSortingUsesMetricAndStableTieBreaker() {
        let rides = [
            makeRide(id: "b", distanceKm: 30),
            makeRide(id: "c", distanceKm: 10),
            makeRide(id: "a", distanceKm: 30),
        ]

        XCTAssertEqual(sortRides(rides, by: .distance, ascending: true).map(\.id), ["c", "a", "b"])
        XCTAssertEqual(sortRides(rides, by: .distance, ascending: false).map(\.id), ["a", "b", "c"])
    }

    func testRouteFilterOptionsAreCountFirstAndDeterministic() {
        let store = DataStore()
        store.rides = [
            makeRide(id: "1", route: "北线"),
            makeRide(id: "2", route: "南线"),
            makeRide(id: "3", route: "北线"),
            makeRide(id: "4", route: "东线"),
        ]

        XCTAssertEqual(store.routes, ["北线", "东线", "南线"])
    }

    func testDateSortingUsesStartTimeBeforeID() {
        var morning = makeRide(id: "z-morning")
        morning.startTime = "07:30"
        var evening = makeRide(id: "a-evening")
        evening.startTime = "18:45"
        var unknown = makeRide(id: "missing")
        unknown.startTime = nil
        let rides = [morning, unknown, evening]
        XCTAssertEqual(sortRides(rides, by: .date, ascending: false).map(\.id), ["a-evening", "z-morning", "missing"])
        XCTAssertEqual(sortRides(rides, by: .date, ascending: true).map(\.id), ["missing", "z-morning", "a-evening"])
        XCTAssertEqual(trendPoints(for: rides, metric: .speed).map(\.id), ["missing", "z-morning", "a-evening"])
    }

    func testMissingFilesClearPreviouslyLoadedProjectData() throws {
        let defaults = UserDefaults.standard
        let previousRoot = defaults.object(forKey: "projectRoot")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            if let previousRoot { defaults.set(previousRoot, forKey: "projectRoot") }
            else { defaults.removeObject(forKey: "projectRoot") }
            try? FileManager.default.removeItem(at: root)
        }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("data"), withIntermediateDirectories: true)
        defaults.set(root, forKey: "projectRoot")
        let store = DataStore()
        store.rides = [makeRide()]
        store.routeColors = ["旧路线": "#ffffff"]
        store.routeOrder = ["旧路线"]
        store.rebuildCoordsCache()
        store.dismissedAutoCoords = [(1, 2)]
        store.locations = [Location(id: "old", name: "旧地标", lat: 1, lng: 2, manual: true, radiusKm: 0.5, isAuto: false)]
        store.load()
        XCTAssertTrue(store.rides.isEmpty)
        XCTAssertTrue(store.routeColors.isEmpty)
        XCTAssertTrue(store.routeOrder.isEmpty)
        XCTAssertTrue(store.coordsCache.isEmpty)
        XCTAssertTrue(store.locations.isEmpty)
        XCTAssertTrue(store.dismissedAutoCoords.isEmpty)
        XCTAssertEqual(store.loadRevision, 1)
    }

    func testTrendPointsKeepMultipleRidesFromSameDay() {
        let rides = [
            makeRide(id: "later-id", date: "2026-07-30", avgSpeedKmh: 26),
            makeRide(id: "earlier-id", date: "2026-07-30", avgSpeedKmh: 24),
        ]

        let points = trendPoints(for: rides, metric: .speed)

        XCTAssertEqual(points.map(\.id), ["earlier-id", "later-id"])
        XCTAssertEqual(Set(points.map(\.id)).count, 2)
    }

    func testTrendPointsOmitMissingSensorValues() {
        let rides = [
            makeRide(id: "without-cadence"),
            makeRide(id: "with-cadence", hasCadence: true, avgCadence: 88),
        ]

        let points = trendPoints(for: rides, metric: .cadence)

        XCTAssertEqual(points.map(\.id), ["with-cadence"])
        XCTAssertEqual(points.first?.value, 88)
    }
}
