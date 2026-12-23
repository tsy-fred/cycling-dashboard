import Foundation

enum AppearancePreference: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "自动"
        case .light: return "明亮"
        case .dark: return "暗调"
        }
    }
}

enum ChainLubeType: String, Codable, CaseIterable, Identifiable {
    case dry
    case wet
    case wax

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dry: return "干性油"
        case .wet: return "湿性油"
        case .wax: return "蜡性润滑"
        }
    }

    var detail: String {
        switch self {
        case .dry: return "干燥、少尘环境；更安静清洁，但雨水后需要尽快补涂"
        case .wet: return "潮湿、雨天环境；更耐水，但更容易吸附灰尘"
        case .wax: return "干燥环境下更耐久；遇到雨水或泥水后应提前检查"
        }
    }
}

struct MaintenancePreferences: Codable, Hashable {
    var chainLubeType: ChainLubeType = .dry
    var dryChainIntervalKm: Double = 100
    var wetChainIntervalKm: Double = 160
    var waxChainIntervalKm: Double = 300
}

struct MaintenanceRule: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var category: String
    var icon: String
    var note: String
    var intervalKm: Double?
    var intervalDays: Int?
    var intervalHours: Double?
    var lastCompletedAt: Date?
    var lastCompletedDistanceKm: Double
    var lastCompletedHours: Double
    var enabled: Bool
    var isBuiltIn: Bool
    var timerRestarted: Bool?
    var hasRecordedCompletion: Bool = false
    var showInDashboard: Bool = true

    enum CodingKeys: String, CodingKey {
        case id, title, category, icon, note
        case intervalKm, intervalDays, intervalHours
        case lastCompletedAt, lastCompletedDistanceKm, lastCompletedHours
        case timerRestarted, enabled, isBuiltIn, hasRecordedCompletion, showInDashboard
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        category = try container.decode(String.self, forKey: .category)
        icon = try container.decode(String.self, forKey: .icon)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        intervalKm = try container.decodeIfPresent(Double.self, forKey: .intervalKm)
        intervalDays = try container.decodeIfPresent(Int.self, forKey: .intervalDays)
        intervalHours = try container.decodeIfPresent(Double.self, forKey: .intervalHours)
        lastCompletedAt = try container.decodeIfPresent(Date.self, forKey: .lastCompletedAt)
        lastCompletedDistanceKm = try container.decodeIfPresent(Double.self, forKey: .lastCompletedDistanceKm) ?? 0
        lastCompletedHours = try container.decodeIfPresent(Double.self, forKey: .lastCompletedHours) ?? 0
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        timerRestarted = try container.decodeIfPresent(Bool.self, forKey: .timerRestarted)
        hasRecordedCompletion = try container.decodeIfPresent(Bool.self, forKey: .hasRecordedCompletion) ?? false
        showInDashboard = try container.decodeIfPresent(Bool.self, forKey: .showInDashboard) ?? true
    }

    init(
        id: String,
        title: String,
        category: String,
        icon: String,
        note: String,
        intervalKm: Double?,
        intervalDays: Int?,
        intervalHours: Double?,
        lastCompletedAt: Date?,
        lastCompletedDistanceKm: Double,
        lastCompletedHours: Double,
        enabled: Bool,
        isBuiltIn: Bool,
        hasRecordedCompletion: Bool = false,
        showInDashboard: Bool = true
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.icon = icon
        self.note = note
        self.intervalKm = intervalKm
        self.intervalDays = intervalDays
        self.intervalHours = intervalHours
        self.lastCompletedAt = lastCompletedAt
        self.lastCompletedDistanceKm = lastCompletedDistanceKm
        self.lastCompletedHours = lastCompletedHours
        self.enabled = enabled
        self.isBuiltIn = isBuiltIn
        self.hasRecordedCompletion = hasRecordedCompletion
        self.showInDashboard = showInDashboard
    }

    func isDue(totalDistanceKm: Double, totalRideHours: Double, now: Date = Date()) -> Bool {
        guard enabled else { return false }

        let mileageDue = intervalKm.map { totalDistanceKm - lastCompletedDistanceKm >= $0 } ?? false
        let hoursDue = intervalHours.map { totalRideHours - lastCompletedHours >= $0 } ?? false
        let daysDue: Bool
        if let intervalDays, let lastCompletedAt {
            let elapsed = Calendar.current.dateComponents([.day], from: lastCompletedAt, to: now).day ?? 0
            daysDue = elapsed >= intervalDays
        } else {
            daysDue = false
        }
        return mileageDue || hoursDue || daysDue
    }

    func progress(totalDistanceKm: Double, totalRideHours: Double, now: Date = Date()) -> Double {
        var values: [Double] = []
        if let intervalKm, intervalKm > 0 {
            values.append(max(0, totalDistanceKm - lastCompletedDistanceKm) / intervalKm)
        }
        if let intervalHours, intervalHours > 0 {
            values.append(max(0, totalRideHours - lastCompletedHours) / intervalHours)
        }
        if let intervalDays, intervalDays > 0, let lastCompletedAt {
            let elapsed = Calendar.current.dateComponents([.day], from: lastCompletedAt, to: now).day ?? 0
            values.append(Double(max(0, elapsed)) / Double(intervalDays))
        }
        return min(values.max() ?? 0, 1)
    }

    var intervalSummary: String {
        var parts: [String] = []
        if let intervalKm { parts.append("每 \(formatNumber(intervalKm)) km") }
        if let intervalDays { parts.append("每 \(intervalDays) 天") }
        if let intervalHours { parts.append("每 \(formatNumber(intervalHours)) 小时") }
        return parts.joined(separator: " 或 ")
    }

    var lastCompletionSummary: String {
        guard hasRecordedCompletion, let lastCompletedAt else { return "尚未记录" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: lastCompletedAt)
    }

    var lastCompletionDetail: String {
        guard hasRecordedCompletion else { return "尚未记录" }
        let distance = formatNumber(lastCompletedDistanceKm)
        return "\(lastCompletionSummary) · \(distance) km"
    }

    func remainingSummary(totalDistanceKm: Double, totalRideHours: Double, now: Date = Date()) -> String {
        guard !isDue(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours, now: now) else {
            return "已到期"
        }

        var parts: [String] = []
        if let intervalKm {
            let remaining = max(0, intervalKm - (totalDistanceKm - lastCompletedDistanceKm))
            parts.append("还剩 \(formatNumber(remaining)) km")
        }
        if let intervalDays, let lastCompletedAt {
            let elapsed = Calendar.current.dateComponents([.day], from: lastCompletedAt, to: now).day ?? 0
            parts.append("还剩 \(max(0, intervalDays - elapsed)) 天")
        }
        if let intervalHours {
            let remaining = max(0, intervalHours - (totalRideHours - lastCompletedHours))
            parts.append("还剩 \(formatNumber(remaining)) 小时")
        }
        return parts.isEmpty ? "未设置周期" : parts.joined(separator: " · ")
    }

    func remainingProgress(totalDistanceKm: Double, totalRideHours: Double, now: Date = Date()) -> Double {
        1 - progress(totalDistanceKm: totalDistanceKm, totalRideHours: totalRideHours, now: now)
    }

    private func formatNumber(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
    }
}

struct MaintenanceData: Codable {
    var history: [ServiceEntry]?
    var version: Int = 2
    var preferences: MaintenancePreferences = MaintenancePreferences()
    var rules: [MaintenanceRule] = []

    static func defaults(
        totalDistanceKm: Double,
        totalRideHours: Double,
        now: Date = Date(),
        baselineDate: Date? = nil,
        baselineDistanceKm: Double = 0,
        baselineHours: Double = 0
    ) -> MaintenanceData {
        let trackingDate = baselineDate ?? now
        let rules = [
            MaintenanceRule(
                id: "chain_lube",
                title: "日常自维护",
                category: "日常",
                icon: "drop.fill",
                note: "自己完成：按润滑类型给链条上油；每次骑行前顺手检查胎压、刹车和明显异响，雨天或泥地后及时擦洗。",
                intervalKm: 100,
                intervalDays: nil,
                intervalHours: nil,
                lastCompletedAt: trackingDate,
                lastCompletedDistanceKm: baselineDistanceKm,
                lastCompletedHours: baselineHours,
                enabled: true,
                isBuiltIn: true
            ),
            MaintenanceRule(
                id: "minor_service",
                title: "小保养（车店周期服务）",
                category: "小保养",
                icon: "wrench.and.screwdriver.fill",
                note: "交给车店：整车和传动清洗、刹车/变速/轮胎/轮组检查、螺丝紧固及基础调校；发现问题应提前处理。",
                intervalKm: 600,
                intervalDays: 60,
                intervalHours: 25,
                lastCompletedAt: trackingDate,
                lastCompletedDistanceKm: baselineDistanceKm,
                lastCompletedHours: baselineHours,
                enabled: true,
                isBuiltIn: true
            ),
            MaintenanceRule(
                id: "major_service",
                title: "大保养（长期全面维护）",
                category: "大保养",
                icon: "bicycle",
                note: "长距离或长期使用后交给车店：深度拆洗、轴承/中轴/花鼓/碗组、线管和制动变速系统全面检查，必要时更换磨损件。",
                intervalKm: 1000,
                intervalDays: 365,
                intervalHours: 100,
                lastCompletedAt: trackingDate,
                lastCompletedDistanceKm: baselineDistanceKm,
                lastCompletedHours: baselineHours,
                enabled: true,
                isBuiltIn: true
            )
        ]
        return MaintenanceData(rules: rules)
    }
}
