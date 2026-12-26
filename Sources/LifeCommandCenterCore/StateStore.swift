import Foundation

/// Atomic JSON persistence, streak calculation, shoulder recovery, AI session tracking, and weekly rollups.
public final class StateStore: @unchecked Sendable {
    public let stateURL: URL
    public private(set) var state: LCCState

    public init(stateURL: URL? = nil, now: Date = Date()) {
        let resolvedURL = stateURL ?? StateStore.defaultStateURL()
        self.stateURL = resolvedURL
        self.state = StateStore.load(from: resolvedURL)
        syncShoulderRecovery(at: now)
        syncMuayLock()
    }

    public static func defaultStateURL() -> URL {
        if let env = ProcessInfo.processInfo.environment["LCC_STATE_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return URL(fileURLWithPath: env)
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("LifeCommandCenter", isDirectory: true)
            .appendingPathComponent("state.json")
    }

    public static func dateKey(for date: Date = Date(), timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    public static func addDays(_ days: Int, to date: Date = Date(), timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.date(byAdding: .day, value: days, to: date) ?? date
    }

    public static func daysBetween(fromDateKey: String, toDateKey: String, timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> Int {
        guard let d1 = parseDateKey(fromDateKey, timeZone: timeZone),
              let d2 = parseDateKey(toDateKey, timeZone: timeZone) else { return 0 }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.dateComponents([.day], from: d1, to: d2).day ?? 0
    }

    public static func parseDateKey(_ key: String, timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    private static func load(from url: URL) -> LCCState {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LCCState.self, from: data) else {
            return LCCState()
        }
        return decoded
    }

    public func save() throws {
        let dir = stateURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .deferredToDate
        var data = try encoder.encode(state)
        data.append(0x0A)
        try data.write(to: stateURL, options: .atomic)
    }

    // MARK: - Shoulder Recovery & Blockers

    public func syncShoulderRecovery(at now: Date = Date()) {
        let today = Self.dateKey(for: now)
        if let target = state.settings.shoulderTargetDate {
            let remaining = max(0, Self.daysBetween(fromDateKey: today, toDateKey: target))
            state.settings.shoulderDaysLeft = remaining
        } else if state.settings.shoulderDaysLeft > 0 {
            let targetDate = Self.addDays(state.settings.shoulderDaysLeft, to: now)
            state.settings.shoulderTargetDate = Self.dateKey(for: targetDate)
        }
        syncMuayLock()
    }

    @discardableResult
    public func decrementShoulderDay(at now: Date = Date()) throws -> Int {
        syncShoulderRecovery(at: now)
        let nextDays = max(0, state.settings.shoulderDaysLeft - 1)
        try setShoulderDays(nextDays, at: now)
        return nextDays
    }

    public func healShoulder(at now: Date = Date()) throws {
        try setShoulderDays(0, at: now)
    }

    public func setShoulderDays(_ days: Int, at now: Date = Date()) throws {
        let clamped = max(0, days)
        state.settings.shoulderDaysLeft = clamped
        if clamped == 0 {
            state.settings.shoulderTargetDate = nil
        } else {
            state.settings.shoulderTargetDate = Self.dateKey(for: Self.addDays(clamped, to: now))
        }
        syncMuayLock()
        try save()
    }

    private func syncMuayLock() {
        let blocked = state.settings.shoulderDaysLeft > 0
        if let idx = state.habits.firstIndex(where: { $0.id == "muay" }) {
            state.habits[idx].blocked = blocked
        }
    }

    public func replaceScheduleBlocks(_ blocks: [ScheduleBlock]) throws {
        state.scheduleBlocks = ConditionsAndNudgeEngine.normalizedSchedule(blocks)
        try save()
    }

    public func updateSettings(_ transform: (inout LCCSettings) -> Void, at now: Date = Date()) throws {
        let prevDays = state.settings.shoulderDaysLeft
        transform(&state.settings)
        if state.settings.shoulderDaysLeft != prevDays {
            try setShoulderDays(state.settings.shoulderDaysLeft, at: now)
        } else {
            syncMuayLock()
            try save()
        }
    }

    // MARK: - Habits & Streaks

    @discardableResult
    public func addHabit(name: String) throws -> HabitItem {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LCCError.invalidData("Habit name cannot be empty")
        }
        if state.habits.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            throw LCCError.invalidData("Habit '\(trimmed)' already exists")
        }
        let habit = HabitItem(id: uniqueHabitID(from: trimmed), emoji: "", name: trimmed, blocked: false)
        state.habits.append(habit)
        try save()
        return habit
    }

    public func removeHabit(id: String) throws {
        guard state.habits.contains(where: { $0.id == id }) else {
            throw LCCError.invalidData("Habit '\(id)' not found")
        }
        state.habits.removeAll { $0.id == id }
        try save()
    }

    private func uniqueHabitID(from name: String) -> String {
        let base = Self.habitSlug(from: name)
        let existing = Set(state.habits.map(\.id))
        if !existing.contains(base) {
            return base
        }
        var suffix = 2
        while existing.contains("\(base)-\(suffix)") {
            suffix += 1
        }
        return "\(base)-\(suffix)"
    }

    static func habitSlug(from name: String) -> String {
        let lowered = name.lowercased()
        var slug = ""
        var lastWasHyphen = false
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                slug.unicodeScalars.append(scalar)
                lastWasHyphen = false
            } else if !lastWasHyphen {
                slug.append("-")
                lastWasHyphen = true
            }
        }
        let trimmed = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "habit" : trimmed
    }

    @discardableResult
    public func toggleHabit(id: String, at now: Date = Date()) throws -> Bool {
        guard let habit = state.habits.first(where: { $0.id == id }) else {
            throw LCCError.invalidData("Habit '\(id)' not found")
        }
        if habit.blocked {
            return false
        }
        let key = Self.dateKey(for: now)
        var current = Set(state.habitLog[key] ?? [])
        let isNowDone: Bool
        if current.contains(id) {
            current.remove(id)
            isNowDone = false
        } else {
            current.insert(id)
            isNowDone = true
        }
        state.habitLog[key] = current.sorted()
        try save()
        return isNowDone
    }

    public func habitSnapshots(at now: Date = Date()) -> [HabitStatusSnapshot] {
        let todayKey = Self.dateKey(for: now)
        let todayDone = Set(state.habitLog[todayKey] ?? [])
        return state.habits.map { habit in
            HabitStatusSnapshot(
                habit: habit,
                doneToday: todayDone.contains(habit.id),
                streakDays: streak(for: habit.id, endingOn: now)
            )
        }
    }

    public func streak(for habitID: String, endingOn date: Date = Date()) -> Int {
        var count = 0
        let todayKey = Self.dateKey(for: date)
        let doneToday = (state.habitLog[todayKey] ?? []).contains(habitID)
        var offset = doneToday ? 0 : -1

        for _ in 0..<365 {
            let d = Self.addDays(offset, to: date)
            let k = Self.dateKey(for: d)
            if (state.habitLog[k] ?? []).contains(habitID) {
                count += 1
                offset -= 1
            } else {
                break
            }
        }
        return count
    }

    public func heatmap28(endingOn date: Date = Date()) -> [WeekDayCell] {
        buildDayCells(count: 28, endingOn: date)
    }

    // MARK: - AI Projects & Sessions

    @discardableResult
    public func addProject(name: String, priority: ProjectPriority, sourceRepo: String? = nil) throws -> AIProject {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LCCError.invalidData("Project name cannot be empty")
        }
        let project = AIProject(id: state.nextProjectId, name: trimmed, priority: priority, sourceRepo: sourceRepo)
        state.nextProjectId += 1
        state.projects.append(project)
        try save()
        return project
    }

    @discardableResult
    public func startOrLinkPulseRepoSession(repoName: String, priority: ProjectPriority = .medium, at now: Date = Date()) throws -> AIProject {
        let trimmed = repoName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LCCError.invalidData("Repository name cannot be empty")
        }
        let target: AIProject
        if let existing = state.projects.first(where: {
            $0.sourceRepo?.caseInsensitiveCompare(trimmed) == .orderedSame ||
            $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            target = existing
        } else {
            target = try addProject(name: trimmed, priority: priority, sourceRepo: trimmed)
        }
        try startSession(projectId: target.id, at: now)
        return target
    }

    public func removeProject(id: Int) throws {
        if state.activeSession?.projectId == id {
            _ = try stopSession()
        }
        state.projects.removeAll { $0.id == id }
        try save()
    }

    public func startSession(projectId: Int, at now: Date = Date()) throws {
        guard let project = state.projects.first(where: { $0.id == projectId }) else {
            throw LCCError.invalidData("Project #\(projectId) not found")
        }
        if state.activeSession != nil {
            _ = try stopSession(at: now)
        }
        state.activeSession = ActiveSession(projectId: project.id, projectName: project.name, startedAt: now)
        try save()
    }

    @discardableResult
    public func stopSession(at now: Date = Date()) throws -> SessionRecord? {
        guard let active = state.activeSession else { return nil }
        let elapsed = max(1, Int(now.timeIntervalSince(active.startedAt)))
        let record = SessionRecord(
            projectId: active.projectId,
            projectName: active.projectName,
            dateKey: Self.dateKey(for: active.startedAt),
            durationSeconds: elapsed,
            startedAt: active.startedAt,
            endedAt: now
        )
        state.sessions.append(record)
        state.activeSession = nil
        try save()
        return record
    }

    // MARK: - Mood & Notes

    public func setMood(_ mood: String?, at now: Date = Date()) throws {
        let key = Self.dateKey(for: now)
        if let mood, !mood.isEmpty {
            state.dailyMood[key] = mood
        } else {
            state.dailyMood.removeValue(forKey: key)
        }
        try save()
    }

    public func setNotes(_ text: String, at now: Date = Date()) throws {
        state.dailyNotes[Self.dateKey(for: now)] = text
        try save()
    }

    public func notes(at now: Date = Date()) -> String {
        state.dailyNotes[Self.dateKey(for: now)] ?? ""
    }

    public func mood(at now: Date = Date()) -> String? {
        state.dailyMood[Self.dateKey(for: now)]
    }

    // MARK: - System Cockpit pins & recents

    public func toggleCockpitPin(id: String) throws {
        if let idx = state.cockpitPinnedIDs.firstIndex(of: id) {
            state.cockpitPinnedIDs.remove(at: idx)
        } else {
            state.cockpitPinnedIDs.append(id)
        }
        try save()
    }

    public func recordCockpitOpen(id: String) throws {
        state.cockpitRecentIDs.removeAll { $0 == id }
        state.cockpitRecentIDs.insert(id, at: 0)
        if state.cockpitRecentIDs.count > NativeAppsBridge.recentOpenLimit {
            state.cockpitRecentIDs = Array(state.cockpitRecentIDs.prefix(NativeAppsBridge.recentOpenLimit))
        }
        try save()
    }

    // MARK: - Week Summary

    public func buildWeekSummary(endingOn date: Date = Date()) -> WeekSummaryReport {
        let days = buildDayCells(count: 7, endingOn: date)
        let totalCompleted = days.reduce(0) { $0 + $1.completedCount }
        let maxPossible = max(1, days.reduce(0) { $0 + $1.availableCount })
        let completionPct = min(100, Int((Double(totalCompleted) / Double(maxPossible) * 100.0).rounded()))

        let totalHours = days.reduce(0.0) { $0 + $1.sessionHours }
        let snapshots = habitSnapshots(at: date)
        let bestStreak = snapshots.map(\.streakDays).max() ?? 0
        let kiteDays = days.filter { $0.completedHabits.contains("kite") }.count
        let gymDays = days.filter { $0.completedHabits.contains("gym") }.count

        let perHabitPct: [(habit: HabitItem, pct: Int)] = state.habits.map { habit in
            let doneCount = days.filter { $0.completedHabits.contains(habit.id) }.count
            let pct = Int((Double(doneCount) / 7.0 * 100.0).rounded())
            return (habit, pct)
        }

        var narrative: [String] = []
        narrative.append("Physical: \(gymDays) gym day(s) and \(kiteDays) kite day(s) logged over the last 7 days.")
        if state.settings.shoulderDaysLeft > 0 {
            narrative.append("Shoulder recovery: \(state.settings.shoulderDaysLeft) day(s) remaining (Muay Thai locked).")
        } else {
            narrative.append("Shoulder cleared — Muay Thai unlocked.")
        }
        narrative.append(String(format: "AI Work: %.1fh tracked across %d recorded session(s).", totalHours, state.sessions.filter { rec in
            days.contains(where: { $0.dateKey == rec.dateKey })
        }.count))
        narrative.append("Habits: \(completionPct)% overall weekly completion (best active streak: \(bestStreak)d).")

        return WeekSummaryReport(
            days: days,
            habitCompletionPct: completionPct,
            totalSessionHours: (totalHours * 10).rounded() / 10,
            bestStreak: bestStreak,
            kiteDays: kiteDays,
            gymDays: gymDays,
            perHabitPct: perHabitPct,
            narrative: narrative
        )
    }

    private func buildDayCells(count: Int, endingOn date: Date) -> [WeekDayCell] {
        let dayFmt = DateFormatter()
        dayFmt.timeZone = TideEngine.fortalezaTimeZone
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.dateFormat = "EEE"

        let currentIDs = Set(state.habits.map(\.id))
        let availCount = max(1, state.habits.filter { !$0.blocked }.count)
        var hoursByDay: [String: Double] = [:]
        for session in state.sessions {
            hoursByDay[session.dateKey, default: 0] += Double(session.durationSeconds) / 3600.0
        }
        if let active = state.activeSession {
            let activeKey = Self.dateKey(for: active.startedAt)
            let secs = max(0, Date().timeIntervalSince(active.startedAt))
            hoursByDay[activeKey, default: 0] += secs / 3600.0
        }

        return (0..<count).map { offsetFromStart in
            let d = Self.addDays(-(count - 1 - offsetFromStart), to: date)
            let key = Self.dateKey(for: d)
            let doneSet = Set(state.habitLog[key] ?? [])
            let currentDone = doneSet.intersection(currentIDs)
            let hours = (hoursByDay[key] ?? 0.0)
            return WeekDayCell(
                dateKey: key,
                dayLabel: dayFmt.string(from: d),
                completedCount: currentDone.count,
                availableCount: availCount,
                sessionHours: (hours * 10).rounded() / 10,
                completedHabits: doneSet
            )
        }
    }
}
