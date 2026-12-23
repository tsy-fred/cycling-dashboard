import Foundation
import SwiftUI
import MapKit

@Observable
final class DataStore {
    var rides: [Ride] = []
    var commutes: [Commute] = []
    var history: [ServiceEntry] = []
    var unreadable: Set<URL> = []
    var fileError: String?
    var deletedRide: Ride?
    var loadRevision = 0
    var locations: [Location] = []
    var routeColors: [String: String] = [:]
    var routeOrder: [String] = []
    var coordsCache: [String: [CLLocationCoordinate2D]] = [:]
    var dismissedAutoCoords: [(lat: Double, lng: Double)] = []
    var maintenanceRules: [MaintenanceRule] = []
    var maintenancePreferences = MaintenancePreferences()

    var projectRoot: URL {
        if let saved = UserDefaults.standard.url(forKey: "projectRoot"), FileManager.default.fileExists(atPath: saved.appendingPathComponent("data").path) {
            return saved
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let known = home.appendingPathComponent("Desktop/projects/cycling-dashboard")
        if FileManager.default.fileExists(atPath: known.appendingPathComponent("data").path) {
            return known
        }
        let current = FileManager.default.currentDirectoryPath
        let currentURL = URL(fileURLWithPath: current)
        let candidates = [currentURL, currentURL.deletingLastPathComponent()]
        for url in candidates {
            let dataPath = url.appendingPathComponent("data").path
            if FileManager.default.fileExists(atPath: dataPath) {
                return url
            }
        }
        let docs = home.appendingPathComponent("Documents/CyclingDashboard")
        try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        return docs
    }

    func setProjectRoot(url: URL) {
        try? FileManager.default.createDirectory(at: url.appendingPathComponent("data"), withIntermediateDirectories: true)
        UserDefaults.standard.set(url, forKey: "projectRoot")
        rides = []
        locations = []
        routeColors = [:]
        routeOrder = []
        coordsCache = [:]
        dismissedAutoCoords = []
        maintenanceRules = []
        maintenancePreferences = MaintenancePreferences()
        load()
    }

    var dataURL: URL { projectRoot.appendingPathComponent("data") }
    var ridesURL: URL { dataURL.appendingPathComponent("rides.json") }
    var locationsURL: URL { dataURL.appendingPathComponent("locations.json") }
    var dismissedAutoURL: URL { dataURL.appendingPathComponent("dismissed_auto.json") }
    var maintenanceURL: URL { dataURL.appendingPathComponent("maintenance.json") }
    var processedURL: URL { projectRoot.appendingPathComponent("__processed__") }

    var totalDistanceKm: Double {
        commuteKm + rides.reduce(0) { $0 + $1.distanceKm }
    }

    var totalRideHours: Double {
        rides.reduce(0) { $0 + $1.movingTimeMin } / 60
    }

    var firstRideDate: Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let dates = rides.compactMap { ride in
            formatter.date(from: "\(ride.date) \(ride.startTime ?? "00:00")")
        }
        return (dates + commutes.map(\.date)).min() ?? Date()
    }

    func rideDate(_ ride: Ride) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: "\(ride.date) \(ride.startTime ?? "00:00")")
    }

    func rideTotals(at date: Date) -> (distanceKm: Double, rideHours: Double) {
        rides.reduce(into: (distanceKm: commutes.filter { $0.date <= date }.reduce(0.0) { $0 + $1.km }, rideHours: 0.0)) { totals, ride in
            guard let rideDate = rideDate(ride), rideDate <= date else { return }
            totals.distanceKm += ride.distanceKm
            totals.rideHours += ride.movingTimeMin / 60
        }
    }

    var visibleMaintenanceRules: [MaintenanceRule] {
        maintenanceRules.filter { $0.enabled && $0.showInDashboard }
    }

    var dueMaintenanceRules: [MaintenanceRule] {
        maintenanceRules.filter {
            $0.isDue(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours)
        }
    }

    var routes: [String] {
        let counts = Dictionary(grouping: rides, by: { $0.route }).mapValues(\.count)
        return Set(rides.map(\.route)).sorted {
            let leftCount = counts[$0, default: 0]
            let rightCount = counts[$1, default: 0]
            if leftCount == rightCount { return $0 < $1 }
            return leftCount > rightCount
        }
    }

    var ridesByRoute: [String: [Ride]] {
        Dictionary(grouping: rides, by: { $0.route })
    }

    func load() {
        unreadable = []
        deletedRide = nil
        history = []
        loadCommutes()
        loadRides()
        loadLocations()
        loadDismissedAutoCoords()
        loadMaintenance()
        autoDetectLocations()
        loadRevision += 1
    }

    func loadRides() {
        guard FileManager.default.fileExists(atPath: ridesURL.path) else {
            rides = []
            routeColors = [:]
            routeOrder = []
            coordsCache = [:]
            return
        }
        do {
            let data = try Data(contentsOf: ridesURL)
            let decoded = try JSONDecoder().decode(RidesData.self, from: data)
            rides = decoded.records
            routeColors = decoded.routeColors
            routeOrder = decoded.routeOrder
            rebuildCoordsCache()
        } catch {
            blockWrite(ridesURL, error)
        }
    }

    func rebuildCoordsCache() {
        coordsCache = Dictionary(uniqueKeysWithValues: rides.map {
            ($0.id, $0.trackPoints.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) })
        })
    }

    func coords(for ride: Ride) -> [CLLocationCoordinate2D] {
        if let c = coordsCache[ride.id] { return c }
        return ride.trackPoints.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
    }

    func loadLocations() {
        guard FileManager.default.fileExists(atPath: locationsURL.path) else {
            locations = []
            return
        }
        do {
            let data = try Data(contentsOf: locationsURL)
            locations = try JSONDecoder().decode([Location].self, from: data)
        } catch {
            blockWrite(locationsURL, error)
        }
    }

    @discardableResult
    func saveRides() -> Bool {
        do {
            try FileManager.default.createDirectory(at: dataURL, withIntermediateDirectories: true)
            let payload = RidesData(
                version: 1,
                lastUpdated: isoNow(),
                routeColors: routeColors,
                routeOrder: routeOrder,
                records: rides
            )
            let data = try JSONEncoder().encode(payload)
            try writeSnapshot(data, to: ridesURL)
            refreshBaselines()
            return true
        } catch {
            fileError = "骑行未保存。\(error.localizedDescription)"
            return false
        }
    }

    func saveLocations() {
        do {
            try FileManager.default.createDirectory(at: dataURL, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(locations)
            try writeSnapshot(data, to: locationsURL)
        } catch {
            fileError = "地标未保存。\(error.localizedDescription)"
        }
    }

    func loadMaintenance() {
        guard FileManager.default.fileExists(atPath: maintenanceURL.path) else {
            let defaults = MaintenanceData.defaults(
                totalDistanceKm: totalDistanceKm,
                totalRideHours: totalRideHours,
                baselineDate: firstRideDate
            )
            maintenancePreferences = defaults.preferences
            maintenanceRules = defaults.rules
            saveMaintenance()
            return
        }
        do {
            let data = try Data(contentsOf: maintenanceURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode(MaintenanceData.self, from: data)
            maintenancePreferences = decoded.preferences
            maintenanceRules = decoded.version < 2
                ? migrateLegacyMaintenanceRules(decoded.rules)
                : decoded.rules
            if maintenanceRules.isEmpty {
                maintenanceRules = MaintenanceData.defaults(
                    totalDistanceKm: totalDistanceKm,
                    totalRideHours: totalRideHours,
                    baselineDate: firstRideDate
                ).rules
            }
            history = decoded.history ?? maintenanceRules.compactMap { rule in
                guard rule.hasRecordedCompletion, let date = rule.lastCompletedAt else { return nil }
                return ServiceEntry(ruleID: rule.id, title: rule.title, date: date)
            }
            refreshBaselines()
            syncChainLubeInterval()
            if decoded.version < 2 {
                saveMaintenance()
            }
        } catch {
            blockWrite(maintenanceURL, error)
        }
    }

    func migrateLegacyMaintenanceRules(_ legacyRules: [MaintenanceRule]) -> [MaintenanceRule] {
        let defaults = MaintenanceData.defaults(
            totalDistanceKm: totalDistanceKm,
            totalRideHours: totalRideHours,
            baselineDate: firstRideDate
        )
        var migrated = defaults.rules

        func mostRecent(_ ids: Set<String>) -> MaintenanceRule? {
            let candidates = legacyRules.filter { ids.contains($0.id) }
            return candidates
                .filter(\.hasRecordedCompletion)
                .max { ($0.lastCompletedAt ?? .distantPast) < ($1.lastCompletedAt ?? .distantPast) }
                ?? candidates.first
        }

        func transfer(_ source: MaintenanceRule?, to index: Int) {
            guard let source else { return }
            migrated[index].lastCompletedAt = source.lastCompletedAt
            migrated[index].lastCompletedDistanceKm = source.lastCompletedDistanceKm
            migrated[index].lastCompletedHours = source.lastCompletedHours
            migrated[index].hasRecordedCompletion = source.hasRecordedCompletion
            migrated[index].enabled = source.enabled
            migrated[index].showInDashboard = source.showInDashboard
        }

        if let dailyIndex = migrated.firstIndex(where: { $0.id == "chain_lube" }) {
            transfer(mostRecent(["chain_lube"]), to: dailyIndex)
        }
        if let minorIndex = migrated.firstIndex(where: { $0.id == "minor_service" }) {
            transfer(mostRecent(["minor_service", "bike_cleaning", "chain_wear", "safety_check", "tubeless_sealant"]), to: minorIndex)
        }
        if let majorIndex = migrated.firstIndex(where: { $0.id == "major_service" }) {
            transfer(mostRecent(["major_service"]), to: majorIndex)
        }
        return migrated
    }

    @discardableResult
    func saveMaintenance() -> Bool {
        do {
            try FileManager.default.createDirectory(at: dataURL, withIntermediateDirectories: true)
            let payload = MaintenanceData(history: history, preferences: maintenancePreferences, rules: maintenanceRules)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(payload)
            try writeSnapshot(data, to: maintenanceURL)
            return true
        } catch {
            fileError = "保养未保存。\(error.localizedDescription)"
            return false
        }
    }

    func setChainLubeType(_ type: ChainLubeType) {
        maintenancePreferences.chainLubeType = type
        syncChainLubeInterval()
        saveMaintenance()
    }

    func chainLubeInterval(for type: ChainLubeType? = nil) -> Double {
        switch type ?? maintenancePreferences.chainLubeType {
        case .dry: return maintenancePreferences.dryChainIntervalKm
        case .wet: return maintenancePreferences.wetChainIntervalKm
        case .wax: return maintenancePreferences.waxChainIntervalKm
        }
    }

    func updateChainLubeInterval(_ intervalKm: Double) {
        let interval = max(10, intervalKm)
        switch maintenancePreferences.chainLubeType {
        case .dry: maintenancePreferences.dryChainIntervalKm = interval
        case .wet: maintenancePreferences.wetChainIntervalKm = interval
        case .wax: maintenancePreferences.waxChainIntervalKm = interval
        }
        if let idx = maintenanceRules.firstIndex(where: { $0.id == "chain_lube" }) {
            maintenanceRules[idx].intervalKm = interval
        }
        saveMaintenance()
    }

    func syncChainLubeInterval() {
        let interval = chainLubeInterval()
        if let idx = maintenanceRules.firstIndex(where: { $0.id == "chain_lube" }) {
            maintenanceRules[idx].intervalKm = interval
        }
    }

    func updateMaintenanceRule(_ rule: MaintenanceRule) {
        guard let idx = maintenanceRules.firstIndex(where: { $0.id == rule.id }) else { return }
        let old = maintenanceRules[idx]
        maintenanceRules[idx] = rule
        if old.lastCompletedAt != rule.lastCompletedAt || old.hasRecordedCompletion != rule.hasRecordedCompletion {
            if old.hasRecordedCompletion, let i = history.lastIndex(where: { $0.ruleID == old.id && $0.date == old.lastCompletedAt }) {
                history.remove(at: i)
            }
            if rule.hasRecordedCompletion, let date = rule.lastCompletedAt {
                history.append(ServiceEntry(ruleID: rule.id, title: rule.title, date: date))
            }
            maintenanceRules[idx].timerRestarted = !rule.hasRecordedCompletion
            refreshBaselines()
        }
        if rule.id == "chain_lube", let intervalKm = rule.intervalKm {
            updateChainLubeInterval(intervalKm)
        } else {
            saveMaintenance()
        }
    }

    func completeMaintenance(id: String, at date: Date = Date()) {
        guard let idx = maintenanceRules.firstIndex(where: { $0.id == id }) else { return }
        let prior = maintenanceRules[idx]
        if let last = maintenanceRules[idx].lastCompletedAt,
           (maintenanceRules[idx].hasRecordedCompletion || maintenanceRules[idx].timerRestarted == true), date < last {
            history.append(ServiceEntry(ruleID: id, title: maintenanceRules[idx].title, date: date))
            if !saveMaintenance() { history.removeLast() }
            return
        }
        let totals = rideTotals(at: date)
        maintenanceRules[idx].lastCompletedAt = date
        maintenanceRules[idx].lastCompletedDistanceKm = totals.distanceKm
        maintenanceRules[idx].lastCompletedHours = totals.rideHours
        maintenanceRules[idx].hasRecordedCompletion = true
        maintenanceRules[idx].timerRestarted = false
        history.append(ServiceEntry(ruleID: id, title: maintenanceRules[idx].title, date: date))
        if !saveMaintenance() { history.removeLast(); maintenanceRules[idx] = prior }
    }

    func recordMaintenance(id: String, at date: Date = Date()) {
        completeMaintenance(id: id, at: date)
    }

    func updateMaintenanceDate(id: String, date: Date) {
        guard let idx = maintenanceRules.firstIndex(where: { $0.id == id }) else { return }
        var rule = maintenanceRules[idx]
        rule.lastCompletedAt = date
        updateMaintenanceRule(rule)
    }

    func resetMaintenanceRule(id: String) {
        guard let idx = maintenanceRules.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        let totals = rideTotals(at: now)
        maintenanceRules[idx].lastCompletedAt = now
        maintenanceRules[idx].lastCompletedDistanceKm = totals.distanceKm
        maintenanceRules[idx].lastCompletedHours = totals.rideHours
        maintenanceRules[idx].timerRestarted = true
        maintenanceRules[idx].hasRecordedCompletion = false
        saveMaintenance()
    }

    func resetMaintenanceDefaults() {
        let defaults = MaintenanceData.defaults(
            totalDistanceKm: totalDistanceKm,
            totalRideHours: totalRideHours,
            baselineDate: firstRideDate
        )
        history = []
        maintenancePreferences = defaults.preferences
        maintenanceRules = defaults.rules
        saveMaintenance()
    }

    func addCustomMaintenanceRule() {
        let id = "custom_\(Int(Date().timeIntervalSince1970))"
        maintenanceRules.append(
            MaintenanceRule(
                id: id,
                title: "自定义保养项目",
                category: "自定义",
                icon: "slider.horizontal.3",
                note: "按你的车辆和骑行习惯设置提醒周期。",
                intervalKm: 500,
                intervalDays: nil,
                intervalHours: nil,
                lastCompletedAt: firstRideDate,
                lastCompletedDistanceKm: 0,
                lastCompletedHours: 0,
                enabled: true,
                isBuiltIn: false
            )
        )
        saveMaintenance()
    }

    func removeMaintenanceRule(id: String) {
        guard let rule = maintenanceRules.first(where: { $0.id == id }), !rule.isBuiltIn else { return }
        maintenanceRules.removeAll { $0.id == id }
        saveMaintenance()
    }

    func loadDismissedAutoCoords() {
        guard FileManager.default.fileExists(atPath: dismissedAutoURL.path) else {
            dismissedAutoCoords = []
            return
        }
        do {
            let data = try Data(contentsOf: dismissedAutoURL)
            let coords = try JSONDecoder().decode([[Double]].self, from: data)
            dismissedAutoCoords = coords.map { ($0[0], $0[1]) }
        } catch {
            print("load dismissed auto coords failed: \(error)")
        }
    }

    func saveDismissedAutoCoords() {
        do {
            try FileManager.default.createDirectory(at: dataURL, withIntermediateDirectories: true)
            let coords = dismissedAutoCoords.map { [$0.lat, $0.lng] }
            let data = try JSONEncoder().encode(coords)
            try data.write(to: dismissedAutoURL, options: .atomic)
        } catch {
            print("save dismissed auto coords failed: \(error)")
        }
    }

    func isDismissed(lat: Double, lng: Double) -> Bool {
        dismissedAutoCoords.contains { haversineKm(lat1: $0.lat, lng1: $0.lng, lat2: lat, lng2: lng) < 0.3 }
    }

    func color(for route: String) -> Color {
        if let hex = routeColors[route] {
            return Color(hex: hex)
        }
        return Color(hex: defaultColor(for: route))
    }

    func defaultColor(for route: String) -> String {
        let palette = ["#2196F3", "#4CAF50", "#FF9800", "#9C27B0", "#E91E63", "#00BCD4", "#795548", "#607D8B"]
        let routes = routes.sorted()
        if let idx = routes.firstIndex(of: route) {
            return palette[idx % palette.count]
        }
        return "#666"
    }

    @discardableResult
    func addRide(_ ride: Ride) -> Bool {
        let colors = routeColors
        let order = routeOrder
        rides.append(ride)
        coordsCache[ride.id] = ride.trackPoints.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
        if !routeOrder.contains(ride.route) {
            routeOrder.append(ride.route)
        }
        if routeColors[ride.route] == nil {
            routeColors[ride.route] = defaultColor(for: ride.route)
        }
        guard saveRides() else {
            rides.removeLast()
            coordsCache.removeValue(forKey: ride.id)
            routeColors = colors
            routeOrder = order
            return false
        }
        return true
    }

    func deleteRide(id: String) {
        guard let index = rides.firstIndex(where: { $0.id == id }) else { return }
        let removed = rides.remove(at: index)
        guard saveRides() else { rides.insert(removed, at: index); return }
        deletedRide = removed
        coordsCache.removeValue(forKey: id)
    }

    func updateRideRoute(id: String, route: String) {
        guard let idx = rides.firstIndex(where: { $0.id == id }) else { return }
        rides[idx].route = route
        if !routeOrder.contains(route) {
            routeOrder.append(route)
        }
        if routeColors[route] == nil {
            routeColors[route] = defaultColor(for: route)
        }
        saveRides()
    }

    func updateLoopSegment(id: String, segment: LoopSegment?) {
        guard let idx = rides.firstIndex(where: { $0.id == id }) else { return }
        rides[idx].loopSegment = segment
        if let segment {
            rides[idx].manualLaps = segment.laps
        }
        saveRides()
    }

    @discardableResult
    func addAINote(rideID: String, content: String, comparisonRideIDs: [String]) -> RideAINote? {
        guard let idx = rides.firstIndex(where: { $0.id == rideID }) else { return nil }
        let note = RideAINote(
            id: UUID().uuidString,
            createdAt: ISO8601DateFormatter().string(from: Date()),
            content: content,
            comparisonRideIDs: comparisonRideIDs
        )
        rides[idx].aiNotes.insert(note, at: 0)
        guard saveRides() else { rides[idx].aiNotes.removeFirst(); return nil }
        return note
    }

    func removeAINote(rideID: String, noteID: String) {
        guard let idx = rides.firstIndex(where: { $0.id == rideID }) else { return }
        rides[idx].aiNotes.removeAll { $0.id == noteID }
        saveRides()
    }

    func addLocation(name: String, lat: Double, lng: Double, radiusKm: Double = 0.5, isAuto: Bool = false) {
        let id = "loc_\(Date().timeIntervalSince1970)_\(Int.random(in: 1000..<9999))"
        locations.append(Location(id: id, name: name, lat: lat, lng: lng, manual: !isAuto, radiusKm: radiusKm, isAuto: isAuto))
        saveLocations()
    }

    func removeLocation(id: String) {
        if let loc = locations.first(where: { $0.id == id }), loc.isAuto {
            dismissedAutoCoords.append((loc.lat, loc.lng))
            saveDismissedAutoCoords()
        }
        locations.removeAll { $0.id == id }
        saveLocations()
    }

    func renameLocation(id: String, name: String) {
        if let idx = locations.firstIndex(where: { $0.id == id }) {
            locations[idx].name = name
            saveLocations()
        }
    }

    func updateLocationRadius(id: String, radiusKm: Double) {
        if let idx = locations.firstIndex(where: { $0.id == id }) {
            locations[idx].radiusKm = radiusKm
            saveLocations()
        }
    }

    func autoDetectLocations() {
        let AUTO_RADIUS_KM = 0.5
        let MIN_COUNT = 3
        var pointCounts: [String: (lat: Double, lng: Double, count: Int)] = [:]

        for ride in rides {
            for point in [(ride.startLat, ride.startLng), (ride.endLat, ride.endLng)] {
                guard let lat = point.0, let lng = point.1 else { continue }
                let key = "\(String(format: "%.4f", lat)),\(String(format: "%.4f", lng))"
                if var existing = pointCounts[key] {
                    existing.count += 1
                    pointCounts[key] = existing
                } else {
                    pointCounts[key] = (lat, lng, 1)
                }
            }
        }

        for (_, point) in pointCounts {
            guard point.count >= MIN_COUNT else { continue }

            let alreadyExists = locations.contains { haversineKm(lat1: $0.lat, lng1: $0.lng, lat2: point.lat, lng2: point.lng) < AUTO_RADIUS_KM }
            let wasDismissed = isDismissed(lat: point.lat, lng: point.lng)

            if !alreadyExists && !wasDismissed {
                let name = inferLocationName(lat: point.lat, lng: point.lng, radiusKm: AUTO_RADIUS_KM)
                addLocation(name: name, lat: point.lat, lng: point.lng, isAuto: true)
            }
        }
    }

    func inferLocationName(lat: Double, lng: Double, radiusKm: Double) -> String {
        var counts: [String: Int] = [:]
        for ride in rides {
            if let rl = ride.startLat, let rn = ride.startLng, haversineKm(lat1: lat, lng1: lng, lat2: rl, lng2: rn) < radiusKm {
                if let m = ride.route.firstMatch(of: /^(.+?)→(.+)$/) {
                    counts[String(m.1), default: 0] += 1
                }
            }
            if let rl = ride.endLat, let rn = ride.endLng, haversineKm(lat1: lat, lng1: lng, lat2: rl, lng2: rn) < radiusKm {
                if let m = ride.route.firstMatch(of: /^(.+?)→(.+)$/) {
                    counts[String(m.2), default: 0] += 1
                }
            }
        }
        if let best = counts.max(by: { $0.value < $1.value }) {
            return best.key
        }
        return "\(String(format: "%.4f", lat)),\(String(format: "%.4f", lng))"
    }

    func matchRouteByGPS(startLat: Double?, startLng: Double?, endLat: Double?, endLng: Double?, trackPoints: [TrackPoint], distanceKm: Double) -> (route: String, reversed: Bool)? {
        guard let startLat, let startLng, let endLat, let endLng else { return nil }
        let isLoop = haversineKm(lat1: startLat, lng1: startLng, lat2: endLat, lng2: endLng) < 1.0
        let GPS_MATCH_KM = 0.5
        var best: (String, Bool)? = nil
        var bestDist = Double.infinity

        for ride in rides {
            guard let rsLat = ride.startLat, let rsLng = ride.startLng, let reLat = ride.endLat, let reLng = ride.endLng else { continue }
            if isLoop {
                let rIsLoop = haversineKm(lat1: rsLat, lng1: rsLng, lat2: reLat, lng2: reLng) < 1.0
                guard rIsLoop else { continue }
                let sd = haversineKm(lat1: startLat, lng1: startLng, lat2: rsLat, lng2: rsLng)
                guard sd < GPS_MATCH_KM else { continue }
                // 形状匹配: 新轨迹采样点到已有轨迹的最小距离均值, 圈数不同(1圈 vs 2圈)也能匹配同一条绕圈路线
                let newSamples = sampleTrackPoints(trackPoints, target: 20)
                let rSamples = sampleTrackPoints(ride.trackPoints, target: 200)
                guard !newSamples.isEmpty, !rSamples.isEmpty else { continue }
                var sum = 0.0
                for p in newSamples {
                    var minD = Double.infinity
                    for q in rSamples {
                        let d = haversineKm(lat1: p.lat, lng1: p.lng, lat2: q.lat, lng2: q.lng)
                        if d < minD { minD = d }
                    }
                    sum += minD
                }
                let avgMinD = sum / Double(newSamples.count)
                if avgMinD < 0.2 && avgMinD < bestDist {
                    bestDist = avgMinD
                    best = (ride.route, false)
                }
            } else {
                let sd = haversineKm(lat1: startLat, lng1: startLng, lat2: rsLat, lng2: rsLng)
                let ed = haversineKm(lat1: endLat, lng1: endLng, lat2: reLat, lng2: reLng)
                if sd + ed < bestDist && sd < GPS_MATCH_KM && ed < GPS_MATCH_KM {
                    bestDist = sd + ed; best = (ride.route, false)
                }
                let sdr = haversineKm(lat1: startLat, lng1: startLng, lat2: reLat, lng2: reLng)
                let edr = haversineKm(lat1: endLat, lng1: endLng, lat2: rsLat, lng2: rsLng)
                if sdr + edr < bestDist * 1.15 && sdr < GPS_MATCH_KM && edr < GPS_MATCH_KM {
                    bestDist = sdr + edr; best = (ride.route, true)
                }
            }
        }
        return best
    }

    func reverseRouteName(_ name: String) -> String {
        if let m = name.firstMatch(of: /^(.+?)→(.+?)(（.*）)?$/) {
            return "\(m.2)→\(m.1)\(m.3 ?? "")"
        }
        return name
    }

    func clearAll() {
        deletedRide = nil
        rides = []
        locations = []
        routeColors = [:]
        routeOrder = []
        coordsCache = [:]
        saveRides()
        saveLocations()
    }

    func importFitResult(_ parsed: ParsedRide) {
        let ride = Ride(
            id: parsed.id,
            filename: parsed.filename,
            route: parsed.route,
            date: parsed.date,
            startTime: parsed.startTime,
            endTime: parsed.endTime,
            distanceKm: parsed.distanceKm,
            avgSpeedKmh: parsed.avgSpeedKmh,
            maxSpeedKmh: parsed.maxSpeedKmh,
            avgHr: parsed.avgHr,
            maxHr: parsed.maxHr,
            calories: parsed.calories,
            elevGainM: parsed.elevGainM,
            minAltM: parsed.minAltM,
            maxAltM: parsed.maxAltM,
            movingTimeMin: parsed.movingTimeMin,
            numLaps: parsed.numLaps,
            manualLaps: parsed.manualLaps,
            notes: parsed.notes,
            hrZones: parsed.hrZones,
            hasCadence: parsed.hasCadence,
            avgCadence: parsed.avgCadence,
            maxCadence: parsed.maxCadence,
            trackPoints: parsed.trackPoints,
            startLat: parsed.startLat,
            startLng: parsed.startLng,
            endLat: parsed.endLat,
            endLng: parsed.endLng,
            loopSegment: parsed.loopSegment
        )
        guard addRide(ride) else { return }

        do {
            try FileManager.default.createDirectory(at: processedURL, withIntermediateDirectories: true)
            let src = URL(fileURLWithPath: parsed.sourcePath)
            let dst = processedURL.appendingPathComponent(src.lastPathComponent)
            if FileManager.default.fileExists(atPath: src.path) && !FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.copyItem(at: src, to: dst)
            }
        } catch {
            print("move processed failed: \(error)")
        }

        autoDetectLocations()
    }
}

struct ParsedRide {
    var id: String
    var filename: String
    var route: String
    var date: String
    var startTime: String?
    var endTime: String?
    var distanceKm: Double
    var avgSpeedKmh: Double
    var maxSpeedKmh: Double
    var avgHr: Double
    var maxHr: Double
    var calories: Double
    var elevGainM: Double
    var minAltM: Double
    var maxAltM: Double
    var movingTimeMin: Double
    var numLaps: Double
    var manualLaps: Int
    var notes: String
    var hrZones: HRZones
    var hasCadence: Bool
    var avgCadence: Double
    var maxCadence: Double
    var trackPoints: [TrackPoint]
    var startLat: Double?
    var startLng: Double?
    var endLat: Double?
    var endLng: Double?
    var loopSegment: LoopSegment?
    var sourcePath: String
}

func isoNow() -> String {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f.string(from: Date())
}
