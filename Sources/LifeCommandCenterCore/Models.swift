import Foundation

public enum LCCError: Error, LocalizedError, Equatable, Sendable {
    case missingResource(String)
    case invalidData(String)
    case networkError(String)

    public var errorDescription: String? {
        switch self {
        case .missingResource(let m), .invalidData(let m), .networkError(let m):
            return m
        }
    }
}

public enum KiteStatus: String, Codable, CaseIterable, Sendable {
    case repair
    case ready

    public var label: String {
        self == .ready ? "Ready to fly" : "In repair"
    }
}

public enum ProjectPriority: String, Codable, CaseIterable, Sendable {
    case high
    case medium
    case low

    public var rank: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }
}

public struct LCCSettings: Codable, Equatable, Sendable {
    public var lat: Double
    public var lon: Double
    public var minWindKt: Double
    public var maxGustsKt: Double
    public var maxTideM: Double
    public var shoulderDaysLeft: Int
    public var shoulderTargetDate: String?
    public var kiteStatus: KiteStatus

    public init(
        lat: Double = -7.115,
        lon: Double = -34.863,
        minWindKt: Double = 10.0,
        maxGustsKt: Double = 24.0,
        maxTideM: Double = 1.6,
        shoulderDaysLeft: Int = 3,
        shoulderTargetDate: String? = nil,
        kiteStatus: KiteStatus = .repair
    ) {
        self.lat = lat
        self.lon = lon
        self.minWindKt = minWindKt
        self.maxGustsKt = maxGustsKt
        self.maxTideM = maxTideM
        self.shoulderDaysLeft = shoulderDaysLeft
        self.shoulderTargetDate = shoulderTargetDate
        self.kiteStatus = kiteStatus
    }
}

public struct HabitItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var emoji: String
    public var name: String
    public var blocked: Bool

    public init(id: String, emoji: String, name: String, blocked: Bool = false) {
        self.id = id
        self.emoji = emoji
        self.name = name
        self.blocked = blocked
    }

    public static var defaults: [HabitItem] {
        [
            HabitItem(id: "gym", emoji: "🏋️", name: "Gym", blocked: false),
            HabitItem(id: "kite", emoji: "🪁", name: "Kitesurfing", blocked: false),
            HabitItem(id: "muay", emoji: "🥊", name: "Muay Thai", blocked: true),
            HabitItem(id: "dogs", emoji: "🐕", name: "Dog Training", blocked: false),
        ]
    }
}

public struct AIProject: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var priority: ProjectPriority

    public init(id: Int, name: String, priority: ProjectPriority) {
        self.id = id
        self.name = name
        self.priority = priority
    }

    public static var defaults: [AIProject] {
        [
            AIProject(id: 1, name: "GMC Portfolio Dashboard", priority: .high),
            AIProject(id: 2, name: "PersonalLifeOS", priority: .high),
            AIProject(id: 3, name: "MCP Integration", priority: .medium),
            AIProject(id: 4, name: "AI Automation Scripts", priority: .medium),
        ]
    }
}

public struct SessionRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var projectId: Int
    public var projectName: String
    public var dateKey: String
    public var durationSeconds: Int
    public var startedAt: Date
    public var endedAt: Date

    public init(
        id: UUID = UUID(),
        projectId: Int,
        projectName: String,
        dateKey: String,
        durationSeconds: Int,
        startedAt: Date,
        endedAt: Date
    ) {
        self.id = id
        self.projectId = projectId
        self.projectName = projectName
        self.dateKey = dateKey
        self.durationSeconds = durationSeconds
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

public struct ActiveSession: Codable, Equatable, Sendable {
    public var projectId: Int
    public var projectName: String
    public var startedAt: Date

    public init(projectId: Int, projectName: String, startedAt: Date) {
        self.projectId = projectId
        self.projectName = projectName
        self.startedAt = startedAt
    }
}

public struct LCCState: Codable, Equatable, Sendable {
    public var settings: LCCSettings
    public var habits: [HabitItem]
    /// Map of `YYYY-MM-DD` -> set of completed habit IDs.
    public var habitLog: [String: [String]]
    public var projects: [AIProject]
    public var nextProjectId: Int
    public var sessions: [SessionRecord]
    public var activeSession: ActiveSession?
    public var dailyMood: [String: String]
    public var dailyNotes: [String: String]

    public init(
        settings: LCCSettings = LCCSettings(),
        habits: [HabitItem] = HabitItem.defaults,
        habitLog: [String: [String]] = [:],
        projects: [AIProject] = AIProject.defaults,
        nextProjectId: Int = 5,
        sessions: [SessionRecord] = [],
        activeSession: ActiveSession? = nil,
        dailyMood: [String: String] = [:],
        dailyNotes: [String: String] = [:]
    ) {
        self.settings = settings
        self.habits = habits
        self.habitLog = habitLog
        self.projects = projects
        self.nextProjectId = nextProjectId
        self.sessions = sessions
        self.activeSession = activeSession
        self.dailyMood = dailyMood
        self.dailyNotes = dailyNotes
    }
}

// MARK: - Tide & Weather Models

public struct TideEvent: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(iso)-\(type)" }
    public var iso: String
    public var height: Double
    public var type: String // "H" or "L"

    public init(iso: String, height: Double, type: String) {
        self.iso = iso
        self.height = height
        self.type = type
    }
}

public enum TideTrend: String, Codable, Sendable {
    case rising
    case falling
    case high
    case low
    case unknown

    public var label: String { rawValue.uppercased() }
    public var arrow: String {
        switch self {
        case .rising: return "↑"
        case .falling: return "↓"
        case .high, .low, .unknown: return ""
        }
    }
}

public struct TideReading: Equatable, Sendable {
    public var height: Double
    public var trend: TideTrend
    public var prev: TideEvent?
    public var next: TideEvent?
    public var fraction: Double

    public init(height: Double, trend: TideTrend, prev: TideEvent?, next: TideEvent?, fraction: Double) {
        self.height = height
        self.trend = trend
        self.prev = prev
        self.next = next
        self.fraction = fraction
    }

    public var formattedHeight: String {
        let sign = height >= 0 ? "+" : ""
        return "\(sign)\(String(format: "%.2f", height))m"
    }
}

public struct TidePoint: Identifiable, Equatable, Sendable {
    public var id: Date { timestamp }
    public var timestamp: Date
    public var height: Double
}

public struct WindCurrent: Equatable, Sendable {
    public var speedKt: Double
    public var gustsKt: Double
    public var speedKmh: Double
    public var gustsKmh: Double
    public var directionDeg: Double
    public var directionLabel: String
    public var temperatureC: Double
    public var fetchedAt: Date

    public init(
        speedKt: Double,
        gustsKt: Double,
        speedKmh: Double,
        gustsKmh: Double,
        directionDeg: Double,
        directionLabel: String,
        temperatureC: Double,
        fetchedAt: Date
    ) {
        self.speedKt = speedKt
        self.gustsKt = gustsKt
        self.speedKmh = speedKmh
        self.gustsKmh = gustsKmh
        self.directionDeg = directionDeg
        self.directionLabel = directionLabel
        self.temperatureC = temperatureC
        self.fetchedAt = fetchedAt
    }
}

public struct WindHourlyPoint: Identifiable, Equatable, Sendable {
    public var id: String { timeISO }
    public var timeISO: String
    public var timestamp: Date
    public var speedKt: Double
    public var gustsKt: Double
    public var directionDeg: Double
}

public enum VerdictState: String, Codable, Sendable {
    case go
    case nogo
    case blocked
    case checking
}

public struct ConditionsVerdict: Equatable, Sendable {
    public var state: VerdictState
    public var headline: String      // "KITE" or "GYM"
    public var badgeText: String     // "GO KITE", "TOO GUSTY", "GYM DAY", "REPAIR"
    public var reason: String
    public var kiteReady: Bool
    public var windOk: Bool?
    public var gustsOk: Bool?
    public var tideOk: Bool?
}

public struct ScheduleBlock: Identifiable, Equatable, Sendable {
    public var id: String { "\(time)-\(name)" }
    public var time: String
    public var name: String
    public var icon: String
    public var detail: String
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int
}

public struct CalendarEventItem: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var calendarTitle: String
    public var isAllDay: Bool
}

public struct NudgeItem: Equatable, Sendable {
    public var icon: String
    public var message: String
    public var tags: [String]

    public init(icon: String, message: String, tags: [String]) {
        self.icon = icon
        self.message = message
        self.tags = tags
    }
}

public struct HabitStatusSnapshot: Identifiable, Equatable, Sendable {
    public var id: String { habit.id }
    public var habit: HabitItem
    public var doneToday: Bool
    public var streakDays: Int
}

public struct WeekDayCell: Identifiable, Equatable, Sendable {
    public var id: String { dateKey }
    public var dateKey: String
    public var dayLabel: String
    public var completedCount: Int
    public var availableCount: Int
    public var sessionHours: Double
    public var completedHabits: Set<String>
}

public struct WeekSummaryReport: Sendable {
    public var days: [WeekDayCell]
    public var habitCompletionPct: Int
    public var totalSessionHours: Double
    public var bestStreak: Int
    public var kiteDays: Int
    public var gymDays: Int
    public var perHabitPct: [(habit: HabitItem, pct: Int)]
    public var narrative: [String]
}

public struct InstalledAppItem: Identifiable, Equatable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var isInstalled: Bool
}
