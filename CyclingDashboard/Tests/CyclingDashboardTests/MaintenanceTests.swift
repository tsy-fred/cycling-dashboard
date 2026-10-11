import Foundation
import XCTest
@testable import CyclingDashboard

final class MaintenanceTests: XCTestCase {
    func testRestartTimerDoesNotRecordCompletedMaintenance() throws {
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
        store.rides = [makeRide(distanceKm: 20)]
        store.maintenanceRules = MaintenanceData.defaults(
            totalDistanceKm: 0, totalRideHours: 0, baselineDate: Date.distantPast
        ).rules
        store.maintenanceRules[0].hasRecordedCompletion = true
        store.resetMaintenanceRule(id: "chain_lube")
        let rule = store.maintenanceRules[0]
        XCTAssertFalse(rule.hasRecordedCompletion)
        XCTAssertEqual(rule.lastCompletedDistanceKm, 20)
        XCTAssertEqual(rule.lastCompletedHours, 1)
        XCTAssertEqual(rule.lastCompletionSummary, "尚未记录")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode(MaintenanceData.self, from: Data(contentsOf: store.maintenanceURL))
        XCTAssertFalse(saved.rules[0].hasRecordedCompletion)
    }

    func testDefaultMaintenanceDataUsesThreeCategories() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let data = MaintenanceData.defaults(
            totalDistanceKm: 0,
            totalRideHours: 0,
            baselineDate: baseline
        )

        XCTAssertEqual(data.rules.map(\.id), ["chain_lube", "minor_service", "major_service"])
        XCTAssertEqual(data.rules.map(\.category), ["日常", "小保养", "大保养"])
        XCTAssertEqual(data.rules[0].intervalKm, 100)
        XCTAssertEqual(data.rules[1].intervalKm, 600)
        XCTAssertEqual(data.rules[2].intervalKm, 1_000)
    }

    func testLegacyMaintenanceRulesMigrateIntoThreeCategories() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let store = DataStore()
        store.rides = [makeRide(id: "first", date: "2026-07-01", distanceKm: 20)]

        let chainDate = baseline.addingTimeInterval(86_400)
        let shopDate = baseline.addingTimeInterval(2 * 86_400)
        let legacyRules = [
            MaintenanceRule(
                id: "chain_lube", title: "链条上油", category: "日常", icon: "drop.fill", note: "",
                intervalKm: 100, intervalDays: nil, intervalHours: nil,
                lastCompletedAt: chainDate, lastCompletedDistanceKm: 40, lastCompletedHours: 2,
                enabled: true, isBuiltIn: true, hasRecordedCompletion: true
            ),
            MaintenanceRule(
                id: "bike_cleaning", title: "整车清洁", category: "小保养", icon: "sparkles", note: "",
                intervalKm: 300, intervalDays: 60, intervalHours: nil,
                lastCompletedAt: shopDate, lastCompletedDistanceKm: 80, lastCompletedHours: 4,
                enabled: false, isBuiltIn: true, hasRecordedCompletion: true, showInDashboard: false
            ),
            MaintenanceRule(
                id: "major_service", title: "大保养", category: "大保养", icon: "bicycle", note: "",
                intervalKm: 1_000, intervalDays: 365, intervalHours: 100,
                lastCompletedAt: baseline, lastCompletedDistanceKm: 10, lastCompletedHours: 1,
                enabled: true, isBuiltIn: true, hasRecordedCompletion: true
            )
        ]

        let migrated = store.migrateLegacyMaintenanceRules(legacyRules)

        XCTAssertEqual(migrated.count, 3)
        XCTAssertEqual(migrated.first(where: { $0.id == "chain_lube" })?.lastCompletedAt, chainDate)
        XCTAssertEqual(migrated.first(where: { $0.id == "minor_service" })?.lastCompletedDistanceKm, 80)
        XCTAssertEqual(migrated.first(where: { $0.id == "minor_service" })?.enabled, false)
        XCTAssertEqual(migrated.first(where: { $0.id == "minor_service" })?.showInDashboard, false)
        XCTAssertEqual(migrated.first(where: { $0.id == "major_service" })?.lastCompletedHours, 1)
    }

    func testMileageReminderBecomesDueAfterConfiguredDistance() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let rule = MaintenanceRule(
            id: "chain",
            title: "链条",
            category: "小保养",
            icon: "drop.fill",
            note: "",
            intervalKm: 100,
            intervalDays: nil,
            intervalHours: nil,
            lastCompletedAt: baseline,
            lastCompletedDistanceKm: 1_000,
            lastCompletedHours: 10,
            enabled: true,
            isBuiltIn: true
        )

        XCTAssertFalse(rule.isDue(totalDistanceKm: 1_099, totalRideHours: 10, now: baseline))
        XCTAssertTrue(rule.isDue(totalDistanceKm: 1_100, totalRideHours: 10, now: baseline))
    }

    func testCalendarAndRideHourTriggersUseEitherCondition() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let rule = MaintenanceRule(
            id: "service",
            title: "小保养",
            category: "小保养",
            icon: "wrench.fill",
            note: "",
            intervalKm: nil,
            intervalDays: 30,
            intervalHours: 25,
            lastCompletedAt: baseline,
            lastCompletedDistanceKm: 0,
            lastCompletedHours: 0,
            enabled: true,
            isBuiltIn: true
        )

        XCTAssertFalse(rule.isDue(totalDistanceKm: 0, totalRideHours: 24, now: baseline))
        XCTAssertTrue(rule.isDue(totalDistanceKm: 0, totalRideHours: 25, now: baseline))
        XCTAssertTrue(rule.isDue(totalDistanceKm: 0, totalRideHours: 0, now: baseline.addingTimeInterval(30 * 86_400)))
    }

    func testDisabledRuleNeverAppearsDue() {
        let rule = MaintenanceRule(
            id: "disabled",
            title: "关闭项目",
            category: "自定义",
            icon: "wrench.fill",
            note: "",
            intervalKm: 1,
            intervalDays: nil,
            intervalHours: nil,
            lastCompletedAt: Date(),
            lastCompletedDistanceKm: 0,
            lastCompletedHours: 0,
            enabled: false,
            isBuiltIn: false
        )

        XCTAssertFalse(rule.isDue(totalDistanceKm: 100, totalRideHours: 10))
    }

    func testInitialTrackingBaselineIsNotShownAsCompletedMaintenance() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let rule = MaintenanceRule(
            id: "new",
            title: "新项目",
            category: "自定义",
            icon: "wrench.fill",
            note: "",
            intervalKm: 100,
            intervalDays: nil,
            intervalHours: nil,
            lastCompletedAt: baseline,
            lastCompletedDistanceKm: 0,
            lastCompletedHours: 0,
            enabled: true,
            isBuiltIn: false
        )

        XCTAssertEqual(rule.lastCompletionSummary, "尚未记录")
    }

    func testRemainingSummaryReportsMileageAndTimeTriggers() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let rule = MaintenanceRule(
            id: "service",
            title: "小保养",
            category: "小保养",
            icon: "wrench.fill",
            note: "",
            intervalKm: 100,
            intervalDays: 30,
            intervalHours: nil,
            lastCompletedAt: baseline,
            lastCompletedDistanceKm: 1_000,
            lastCompletedHours: 10,
            enabled: true,
            isBuiltIn: true,
            hasRecordedCompletion: true
        )

        XCTAssertEqual(
            rule.remainingSummary(
                totalDistanceKm: 1_040,
                totalRideHours: 10,
                now: baseline.addingTimeInterval(10 * 86_400)
            ),
            "还剩 60 km · 还剩 20 天"
        )
    }

    func testRemainingProgressStartsFullAndReachesZeroAtDue() {
        let baseline = Date(timeIntervalSince1970: 1_700_000_000)
        let rule = MaintenanceRule(
            id: "chain",
            title: "链条",
            category: "小保养",
            icon: "drop.fill",
            note: "",
            intervalKm: 100,
            intervalDays: nil,
            intervalHours: nil,
            lastCompletedAt: baseline,
            lastCompletedDistanceKm: 1_000,
            lastCompletedHours: 0,
            enabled: true,
            isBuiltIn: true,
            hasRecordedCompletion: true
        )

        XCTAssertEqual(rule.remainingProgress(totalDistanceKm: 1_000, totalRideHours: 0, now: baseline), 1)
        XCTAssertEqual(rule.remainingProgress(totalDistanceKm: 1_100, totalRideHours: 0, now: baseline), 0)
    }

    func testRideTotalsCanBeCalculatedAtHistoricalMaintenanceDate() {
        let store = DataStore()
        store.rides = [
            makeRide(id: "old", date: "2026-07-01", distanceKm: 20),
            makeRide(id: "new", date: "2026-07-10", distanceKm: 30)
        ]

        let firstRideDate = store.rideDate(store.rides[0])!
        let totals = store.rideTotals(at: firstRideDate)

        XCTAssertEqual(totals.distanceKm, 20)
        XCTAssertEqual(totals.rideHours, 1)
    }
}
