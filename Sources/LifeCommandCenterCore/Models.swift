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
    public var enableKiteNotifications: Bool

    public init(
        lat: Double = -7.115,
        lon: Double = -34.863,
        minWindKt: Double = 10.0,
        maxGustsKt: Double = 24.0,
        maxTideM: Double = 1.6,
        shoulderDaysLeft: Int = 3,
        shoulderTargetDate: String? = nil,
        kiteStatus: KiteStatus = .repair,
        enableKiteNotifications: Bool = false
    ) {
        self.lat = lat
        self.lon = lon
        self.minWindKt = minWindKt
        self.maxGustsKt = maxGustsKt
        self.maxTideM = maxTideM
        self.shoulderDaysLeft = shoulderDaysLeft
        self.shoulderTargetDate = shoulderTargetDate
        self.kiteStatus = kiteStatus
        self.enableKiteNotifications = enableKiteNotifications
    }

    private enum CodingKeys: String, CodingKey {
        case lat, lon, minWindKt, maxGustsKt, maxTideM, shoulderDaysLeft, shoulderTargetDate, kiteStatus, enableKiteNotifications
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = LCCSettings()
        self.lat = try c.decodeIfPresent(Double.self, forKey: .lat) ?? defaults.lat
        self.lon = try c.decodeIfPresent(Double.self, forKey: .lon) ?? defaults.lon
        self.minWindKt = try c.decodeIfPresent(Double.self, forKey: .minWindKt) ?? defaults.minWindKt
        self.maxGustsKt = try c.decodeIfPresent(Double.self, forKey: .maxGustsKt) ?? defaults.maxGustsKt
        self.maxTideM = try c.decodeIfPresent(Double.self, forKey: .maxTideM) ?? defaults.maxTideM
        self.shoulderDaysLeft = try c.decodeIfPresent(Int.self, forKey: .shoulderDaysLeft) ?? defaults.shoulderDaysLeft
        self.shoulderTargetDate = try c.decodeIfPresent(String.self, forKey: .shoulderTargetDate)
        self.kiteStatus = try c.decodeIfPresent(KiteStatus.self, forKey: .kiteStatus) ?? defaults.kiteStatus
        self.enableKiteNotifications = try c.decodeIfPresent(Bool.self, forKey: .enableKiteNotifications) ?? defaults.enableKiteNotifications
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
            HabitItem(id: "gym", emoji: "", name: "Gym", blocked: false),
            HabitItem(id: "kite", emoji: "", name: "Kitesurfing", blocked: false),
            HabitItem(id: "muay", emoji: "", name: "Muay Thai", blocked: true),
            HabitItem(id: "dogs", emoji: "", name: "Dog Training", blocked: false),
        ]
    }
}

public struct AIProject: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var priority: ProjectPriority
    public var sourceRepo: String?

    public init(id: Int, name: String, priority: ProjectPriority, sourceRepo: String? = nil) {
        self.id = id
        self.name = name
        self.priority = priority
        self.sourceRepo = sourceRepo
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
    /// Companion catalog IDs (`InstalledAppItem.id`) pinned in System Cockpit.
    public var cockpitPinnedIDs: [String]
    /// Recently opened companion catalog IDs, newest first.
    public var cockpitRecentIDs: [String]
    /// Daily blocks shown on Today. Missing files keep `ScheduleBlock.defaults`.
    public var scheduleBlocks: [ScheduleBlock]

    public init(
        settings: LCCSettings = LCCSettings(),
        habits: [HabitItem] = HabitItem.defaults,
        habitLog: [String: [String]] = [:],
        projects: [AIProject] = AIProject.defaults,
        nextProjectId: Int = 5,
        sessions: [SessionRecord] = [],
        activeSession: ActiveSession? = nil,
        dailyMood: [String: String] = [:],
        dailyNotes: [String: String] = [:],
        cockpitPinnedIDs: [String] = [],
        cockpitRecentIDs: [String] = [],
        scheduleBlocks: [ScheduleBlock] = ScheduleBlock.defaults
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
        self.cockpitPinnedIDs = cockpitPinnedIDs
        self.cockpitRecentIDs = cockpitRecentIDs
        self.scheduleBlocks = scheduleBlocks
    }

    private enum CodingKeys: String, CodingKey {
        case settings, habits, habitLog, projects, nextProjectId, sessions, activeSession
        case dailyMood, dailyNotes, cockpitPinnedIDs, cockpitRecentIDs, scheduleBlocks
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = LCCState()
        self.settings = try c.decodeIfPresent(LCCSettings.self, forKey: .settings) ?? defaults.settings
        self.habits = try c.decodeIfPresent([HabitItem].self, forKey: .habits) ?? defaults.habits
        self.habitLog = try c.decodeIfPresent([String: [String]].self, forKey: .habitLog) ?? [:]
        self.projects = try c.decodeIfPresent([AIProject].self, forKey: .projects) ?? defaults.projects
        self.nextProjectId = try c.decodeIfPresent(Int.self, forKey: .nextProjectId) ?? defaults.nextProjectId
        self.sessions = try c.decodeIfPresent([SessionRecord].self, forKey: .sessions) ?? []
        self.activeSession = try c.decodeIfPresent(ActiveSession.self, forKey: .activeSession)
        self.dailyMood = try c.decodeIfPresent([String: String].self, forKey: .dailyMood) ?? [:]
        self.dailyNotes = try c.decodeIfPresent([String: String].self, forKey: .dailyNotes) ?? [:]
        self.cockpitPinnedIDs = try c.decodeIfPresent([String].self, forKey: .cockpitPinnedIDs) ?? []
        self.cockpitRecentIDs = try c.decodeIfPresent([String].self, forKey: .cockpitRecentIDs) ?? []
        self.scheduleBlocks = try c.decodeIfPresent([ScheduleBlock].self, forKey: .scheduleBlocks) ?? defaults.scheduleBlocks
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
    public var isEstimated: Bool

    public init(height: Double, trend: TideTrend, prev: TideEvent?, next: TideEvent?, fraction: Double, isEstimated: Bool = false) {
        self.height = height
        self.trend = trend
        self.prev = prev
        self.next = next
        self.fraction = fraction
        self.isEstimated = isEstimated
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

    public init(
        timeISO: String,
        timestamp: Date,
        speedKt: Double,
        gustsKt: Double,
        directionDeg: Double
    ) {
        self.timeISO = timeISO
        self.timestamp = timestamp
        self.speedKt = speedKt
        self.gustsKt = gustsKt
        self.directionDeg = directionDeg
    }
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

    public init(
        state: VerdictState,
        headline: String,
        badgeText: String,
        reason: String,
        kiteReady: Bool,
        windOk: Bool? = nil,
        gustsOk: Bool? = nil,
        tideOk: Bool? = nil
    ) {
        self.state = state
        self.headline = headline
        self.badgeText = badgeText
        self.reason = reason
        self.kiteReady = kiteReady
        self.windOk = windOk
        self.gustsOk = gustsOk
        self.tideOk = tideOk
    }
}

public struct ScheduleBlock: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var icon: String
    public var detail: String
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int

    public var time: String {
        String(format: "%02d:%02d", startHour, startMinute)
    }

    public init(
        id: String,
        name: String,
        icon: String = "",
        detail: String,
        startHour: Int,
        startMinute: Int,
        endHour: Int,
        endMinute: Int
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.detail = detail
        self.startHour = startHour
        self.startMinute = startMinute
        self.endHour = endHour
        self.endMinute = endMinute
    }

    public static var defaults: [ScheduleBlock] {
        [
            ScheduleBlock(id: "sleep", name: "Sleep", detail: "Target bedtime", startHour: 23, startMinute: 0, endHour: 7, endMinute: 0),
            ScheduleBlock(id: "wake", name: "Wake up", detail: "Morning begins", startHour: 7, startMinute: 0, endHour: 8, endMinute: 0),
            ScheduleBlock(id: "breakfast", name: "Breakfast", detail: "Fuel up", startHour: 8, startMinute: 0, endHour: 9, endMinute: 0),
            ScheduleBlock(id: "physical", name: "Physical block", detail: "Gym or Kite", startHour: 9, startMinute: 0, endHour: 12, endMinute: 0),
            ScheduleBlock(id: "lunch", name: "Recovery / Lunch", detail: "Rest & refuel", startHour: 12, startMinute: 0, endHour: 14, endMinute: 0),
            ScheduleBlock(id: "ai", name: "AI Projects", detail: "Deep work", startHour: 14, startMinute: 0, endHour: 18, endMinute: 0),
            ScheduleBlock(id: "free", name: "Free / Dog time", detail: "Wind down", startHour: 18, startMinute: 0, endHour: 20, endMinute: 0),
            ScheduleBlock(id: "dinner", name: "Dinner / Relax", detail: "Evening routine", startHour: 20, startMinute: 0, endHour: 23, endMinute: 0),
        ]
    }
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

public enum CompanionKind: String, Codable, CaseIterable, Sendable {
    case app
    case launcher
    case tool

    public var label: String {
        switch self {
        case .app: return "App"
        case .launcher: return "Launcher"
        case .tool: return "CLI"
        }
    }
}

public enum CompanionCategory: String, Codable, CaseIterable, Sendable {
    case dailyOps
    case health
    case finance
    case metal3D
    case business
    case pix
    case other

    public var title: String {
        switch self {
        case .dailyOps: return "Daily ops"
        case .health: return "Health"
        case .finance: return "Finance"
        case .metal3D: return "Metal/3D"
        case .business: return "Business"
        case .pix: return "Pix"
        case .other: return "Other"
        }
    }

    public var sortRank: Int {
        switch self {
        case .dailyOps: return 0
        case .health: return 1
        case .pix: return 2
        case .business: return 3
        case .metal3D: return 4
        case .finance: return 5
        case .other: return 6
        }
    }
}

public struct InstalledAppItem: Identifiable, Equatable, Sendable, Codable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var isInstalled: Bool
    public var kind: CompanionKind
    public var category: CompanionCategory
    public var bundleVersion: String?
    public var modifiedAt: Date?
    public var isFinanceLauncher: Bool

    public init(
        name: String,
        path: String,
        isInstalled: Bool,
        kind: CompanionKind = .app,
        category: CompanionCategory = .other,
        bundleVersion: String? = nil,
        modifiedAt: Date? = nil,
        isFinanceLauncher: Bool = false
    ) {
        self.name = name
        self.path = path
        self.isInstalled = isInstalled
        self.kind = kind
        self.category = category
        self.bundleVersion = bundleVersion
        self.modifiedAt = modifiedAt
        self.isFinanceLauncher = isFinanceLauncher
    }
}

public struct CompanionCategoryGroup: Identifiable, Equatable, Sendable {
    public var id: String { category.rawValue }
    public var category: CompanionCategory
    public var items: [InstalledAppItem]

    public init(category: CompanionCategory, items: [InstalledAppItem]) {
        self.category = category
        self.items = items
    }
}

// MARK: - Reminders, ProjectPulse & Kite Window Models

public enum ReminderBandKind: String, Codable, CaseIterable, Sendable {
    case overdue
    case today
    case upcoming

    public var title: String {
        switch self {
        case .overdue: return "Overdue"
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        }
    }

    public var tintName: String {
        switch self {
        case .overdue: return "orange"
        case .today: return "blue"
        case .upcoming: return "teal"
        }
    }
}

public struct ReminderItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var dueDate: Date?
    public var hasTime: Bool
    public var listName: String
    public var priority: Int
    public var notes: String?
    public var isCompleted: Bool

    public init(
        id: String,
        title: String,
        dueDate: Date? = nil,
        hasTime: Bool = true,
        listName: String = "Reminders",
        priority: Int = 0,
        notes: String? = nil,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.title = title
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.listName = listName
        self.priority = priority
        self.notes = notes
        self.isCompleted = isCompleted
    }

    public func detailLabel(relativeTo now: Date = Date(), timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let startOfToday = cal.startOfDay(for: now)

        let when: String
        if let dueDate {
            let fmt = DateFormatter()
            fmt.timeZone = timeZone
            fmt.locale = Locale(identifier: "en_US_POSIX")
            if hasTime {
                fmt.dateFormat = dueDate < startOfToday ? "MMM d, HH:mm" : (cal.isDate(dueDate, inSameDayAs: now) ? "HH:mm" : "EEE HH:mm")
            } else {
                fmt.dateFormat = "MMM d"
            }
            let formatted = fmt.string(from: dueDate)
            when = dueDate < startOfToday ? "Overdue · \(formatted)" : formatted
        } else {
            when = "No due date"
        }

        let trimmedList = listName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedList.isEmpty ? when : "\(when) · \(trimmedList)"
    }

    /// Apple Reminders encodes "High" priority as 1...4 (1 is highest). 0 is none, 5 medium, 6...9 low.
    public var isHighPriority: Bool {
        (1...4).contains(priority)
    }

    /// True when the item has a due date earlier than the start of `now`'s day.
    public func isOverdue(at now: Date = Date(), timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> Bool {
        guard let dueDate else { return false }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return dueDate < cal.startOfDay(for: now)
    }
}

/// Pinned "Focus" buckets for the Today view: URGENT (high-priority or overdue) and TODAY (due today, deduped).
public struct ReminderFocusSummary: Equatable, Sendable {
    public var urgent: [ReminderItem]
    public var today: [ReminderItem]

    public init(urgent: [ReminderItem] = [], today: [ReminderItem] = []) {
        self.urgent = urgent
        self.today = today
    }

    public var urgentCount: Int { urgent.count }
    public var todayCount: Int { today.count }
    public var isEmpty: Bool { urgent.isEmpty && today.isEmpty }
}

public struct ReminderBand: Identifiable, Equatable, Sendable {
    public var kind: ReminderBandKind
    public var items: [ReminderItem]
    public var id: String { kind.rawValue }

    public init(kind: ReminderBandKind, items: [ReminderItem]) {
        self.kind = kind
        self.items = items
    }
}

public struct ReminderListDivision: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var systemImage: String
    public var tintName: String
    public var items: [ReminderItem]
    public var isPrimary: Bool

    public init(
        id: String,
        title: String,
        systemImage: String,
        tintName: String,
        items: [ReminderItem],
        isPrimary: Bool
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.tintName = tintName
        self.items = items
        self.isPrimary = isPrimary
    }
}

public struct PulseRepoItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(kind)-\(name)" }
    public var name: String
    public var branch: String
    public var state: String
    public var changes: Int
    public var kind: String
    public var lastCommitRelative: String?
    public var lastMessage: String?

    public init(
        name: String,
        branch: String = "—",
        state: String = "unknown",
        changes: Int = 0,
        kind: String = "Project",
        lastCommitRelative: String? = nil,
        lastMessage: String? = nil
    ) {
        self.name = name
        self.branch = branch
        self.state = state
        self.changes = changes
        self.kind = kind
        self.lastCommitRelative = lastCommitRelative
        self.lastMessage = lastMessage
    }
}

public struct PulseSnapshotSummary: Codable, Equatable, Sendable {
    public var generatedAt: String
    public var localGit: Int
    public var attentionCount: Int
    public var portfolioCount: Int
    public var attentionRepos: [PulseRepoItem]
    public var allRepos: [PulseRepoItem]
    public var isStale: Bool
    public var briefTitle: String?
    public var briefGeneratedAt: String?

    public init(
        generatedAt: String,
        localGit: Int,
        attentionCount: Int,
        portfolioCount: Int,
        attentionRepos: [PulseRepoItem],
        allRepos: [PulseRepoItem],
        isStale: Bool,
        briefTitle: String? = nil,
        briefGeneratedAt: String? = nil
    ) {
        self.generatedAt = generatedAt
        self.localGit = localGit
        self.attentionCount = attentionCount
        self.portfolioCount = portfolioCount
        self.attentionRepos = attentionRepos
        self.allRepos = allRepos
        self.isStale = isStale
        self.briefTitle = briefTitle
        self.briefGeneratedAt = briefGeneratedAt
    }
}

public struct KiteWindow: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(Int(start.timeIntervalSince1970))-\(Int(end.timeIntervalSince1970))" }
    public var start: Date
    public var end: Date
    public var minWindKt: Double
    public var maxWindKt: Double
    public var maxGustKt: Double
    public var directionLabel: String
    public var minTideM: Double
    public var maxTideM: Double
    public var hourCount: Int

    public init(
        start: Date,
        end: Date,
        minWindKt: Double,
        maxWindKt: Double,
        maxGustKt: Double,
        directionLabel: String,
        minTideM: Double,
        maxTideM: Double,
        hourCount: Int
    ) {
        self.start = start
        self.end = end
        self.minWindKt = minWindKt
        self.maxWindKt = maxWindKt
        self.maxGustKt = maxGustKt
        self.directionLabel = directionLabel
        self.minTideM = minTideM
        self.maxTideM = maxTideM
        self.hourCount = hourCount
    }
}
