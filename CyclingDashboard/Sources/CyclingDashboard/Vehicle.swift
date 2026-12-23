import Foundation

struct Commute: Codable, Equatable {
    static let defaultDistance = 4.0
    static func parseDistance(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "，", with: ".").replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0.001 else { return nil }
        return value
    }
    var date: Date
    var km: Double
    static func day(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year,.month,.day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}

struct ServiceEntry: Codable, Identifiable {
    var id = UUID()
    let ruleID: String
    let title: String
    var date: Date
}

extension DataStore {
    var commuteURL: URL { dataURL.appendingPathComponent("daily_rides.json") }
    var commuteKm: Double { commutes.reduce(0) { $0 + $1.km } }

    func writeSnapshot(_ data: Data, to url: URL) throws {
        if unreadable.contains(url) { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: dataURL, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            try Data(contentsOf: url).write(to: url.appendingPathExtension("backup"), options: .atomic)
        }
        try data.write(to: url, options: .atomic)
    }

    func loadCommutes() {
        commutes = []
        guard FileManager.default.fileExists(atPath: commuteURL.path) else { return }
        do {
            commutes = try JSONDecoder().decode([Commute].self, from: Data(contentsOf: commuteURL))
        } catch { blockWrite(commuteURL, error) }
    }

    func blockWrite(_ url: URL, _ error: Error) {
        unreadable.insert(url)
        fileError = "无法读取 \(url.lastPathComponent)，已禁止覆盖。\n\(error.localizedDescription)"
    }

    @discardableResult
    func replaceCommutes(_ next: [Commute]) -> Bool {
        do {
            try writeSnapshot(JSONEncoder().encode(next), to: commuteURL)
            commutes = next
            refreshBaselines()
            return true
        } catch { fileError = "通勤未保存。\(error.localizedDescription)"; return false }
    }

    func refreshBaselines() {
        for i in maintenanceRules.indices {
            let rule = maintenanceRules[i]
            if rule.hasRecordedCompletion || rule.timerRestarted == true, let date = rule.lastCompletedAt {
                let totals = rideTotals(at: date)
                maintenanceRules[i].lastCompletedDistanceKm = totals.distanceKm
                maintenanceRules[i].lastCompletedHours = totals.rideHours
            } else {
                maintenanceRules[i].lastCompletedAt = firstRideDate
                maintenanceRules[i].lastCompletedDistanceKm = 0
                maintenanceRules[i].lastCompletedHours = 0
            }
        }
    }
}

extension Array where Element == Ride {
    var movingAverage: Double {
        let timed = filter { $0.movingTimeMin > 0 }
        let minutes = timed.reduce(0) { $0 + $1.movingTimeMin }
        return minutes > 0 ? timed.reduce(0) { $0 + $1.distanceKm } * 60 / minutes : 0
    }
}
