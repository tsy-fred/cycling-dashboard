import XCTest
@testable import CyclingDashboard

final class VehicleTests: XCTestCase {
    private func isolated(_ test: (DataStore) throws -> Void) throws {
        let defaults = UserDefaults.standard
        let original = defaults.object(forKey: "projectRoot")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            defaults.set(original, forKey: "projectRoot")
            try? FileManager.default.removeItem(at: root)
        }
        let store = DataStore()
        try FileManager.default.createDirectory(at: root.appendingPathComponent("data"), withIntermediateDirectories: true)
        defaults.set(root, forKey: "projectRoot")
        guard store.projectRoot.path == root.path else { XCTFail("Expected temporary root"); return }
        store.load()
        try test(store)
    }

    func testBackfillBeforeAndAfterMaintenance() throws {
        try isolated { store in
            let ride = makeRide()
            let date = try XCTUnwrap(store.rideDate(ride))
            store.completeMaintenance(id: "chain_lube", at: date)
            store.completeMaintenance(id: "chain_lube", at: date.addingTimeInterval(-600))
            XCTAssertTrue(store.replaceCommutes([Commute(date: date.addingTimeInterval(-60), km: 4),
                                                 Commute(date: date.addingTimeInterval(60), km: 2)]))
            store.addRide(ride)
            XCTAssertEqual(store.totalDistanceKm, 26)
            XCTAssertEqual(store.maintenanceRules[0].lastCompletedDistanceKm, 24)
            store.deleteRide(id: ride.id)
            store.load()
            XCTAssertEqual(store.history.count, 2)
            XCTAssertEqual(store.maintenanceRules[0].lastCompletedDistanceKm, 4)
            XCTAssertEqual(store.totalDistanceKm, 6)
            XCTAssertEqual(store.totalRideHours, 0)
        }
    }

    func testRestartSurvivesReload() throws {
        try isolated { store in
            store.replaceCommutes([Commute(date: Date().addingTimeInterval(-600), km: 4)])
            store.resetMaintenanceRule(id: "chain_lube")
            store.load()
            XCTAssertEqual(store.maintenanceRules[0].lastCompletedDistanceKm, 4)
            XCTAssertFalse(store.maintenanceRules[0].hasRecordedCompletion)
            XCTAssertTrue(store.history.isEmpty)
        }
    }

    func testCorruptFileCannotBeOverwritten() throws {
        try isolated { store in
            let damaged = Data("broken".utf8)
            try damaged.write(to: store.ridesURL)
            store.load()
            XCTAssertFalse(store.addRide(makeRide()))
            XCTAssertTrue(store.rides.isEmpty)
            XCTAssertEqual(try Data(contentsOf: store.ridesURL), damaged)
        }
    }

    func testBackupAndUndoSource() throws {
        try isolated { store in
            store.addRide(makeRide())
            let original = try Data(contentsOf: store.ridesURL)
            store.deleteRide(id: "ride-1")
            XCTAssertEqual(try Data(contentsOf: store.ridesURL.appendingPathExtension("backup")), original)
            XCTAssertTrue(store.addRide(try XCTUnwrap(store.deletedRide)))
            XCTAssertEqual(store.rides.count, 1)
        }
    }

    func testCustomDistance() {
        XCTAssertEqual(Commute.parseDistance(" 3.75 "), 3.75)
        XCTAssertEqual(Commute.parseDistance("6，2"), 6.2)
        for bad in ["", "nan", "inf", "0", "-1", "1.2.3"] {
            XCTAssertNil(Commute.parseDistance(bad))
        }
    }

    func testSpeedWeightedByTime() {
        var short = makeRide(distanceKm: 4)
        short.movingTimeMin = 12
        XCTAssertEqual([makeRide(distanceKm: 32), short].movingAverage, 30)
    }
}
