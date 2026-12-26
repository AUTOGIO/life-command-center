import Foundation
import LifeCommandCenterCore
import XCTest

final class ConditionsAndStateTests: XCTestCase {
    func testConditionsVerdictLogic() {
        let windGood = WindCurrent(
            speedKt: 15.0,
            gustsKt: 19.0,
            speedKmh: 27.8,
            gustsKmh: 35.2,
            directionDeg: 110,
            directionLabel: "E",
            temperatureC: 29,
            fetchedAt: Date()
        )
        let tideSafe = TideReading(height: 1.1, trend: .rising, prev: nil, next: nil, fraction: 0.5)

        // Kites in repair -> blocked GYM
        var settings = LCCSettings(kiteStatus: .repair)
        let blocked = ConditionsAndNudgeEngine.evaluateConditions(settings: settings, wind: windGood, tide: tideSafe)
        XCTAssertEqual(blocked.state, .blocked)
        XCTAssertEqual(blocked.headline, "GYM")

        // Ready + good wind + safe tide -> GO KITE
        settings.kiteStatus = .ready
        let go = ConditionsAndNudgeEngine.evaluateConditions(settings: settings, wind: windGood, tide: tideSafe)
        XCTAssertEqual(go.state, .go)
        XCTAssertEqual(go.badgeText, "GO KITE")

        // Gusts exceed maxGustsKt -> TOO GUSTY
        var gusty = windGood
        gusty.gustsKt = 28.0
        let tooGusty = ConditionsAndNudgeEngine.evaluateConditions(settings: settings, wind: gusty, tide: tideSafe)
        XCTAssertEqual(tooGusty.state, .nogo)
        XCTAssertEqual(tooGusty.badgeText, "TOO GUSTY")
    }

    func testStatePersistenceShoulderUnlockAndWeekRollup() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("lcc-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempDir) }
        let stateURL = tempDir.appendingPathComponent("state.json")

        let now = Date()
        let store = StateStore(stateURL: stateURL, now: now)

        // Shoulder starts at 3d -> muay is blocked
        XCTAssertEqual(store.state.settings.shoulderDaysLeft, 3)
        XCTAssertTrue(store.state.habits.first { $0.id == "muay" }?.blocked ?? false)

        // Decrement by 1 -> 2d
        let rem = try store.decrementShoulderDay(at: now)
        XCTAssertEqual(rem, 2)

        // Heal -> unlocks muay
        try store.healShoulder(at: now)
        XCTAssertEqual(store.state.settings.shoulderDaysLeft, 0)
        XCTAssertFalse(store.state.habits.first { $0.id == "muay" }?.blocked ?? true)

        // Toggle gym & dogs today
        XCTAssertTrue(try store.toggleHabit(id: "gym", at: now))
        XCTAssertTrue(try store.toggleHabit(id: "dogs", at: now))

        // Add project & record AI work session
        let proj = try store.addProject(name: "Swift Native Test", priority: .high)
        try store.startSession(projectId: proj.id, at: now.addingTimeInterval(-3600))
        let rec = try store.stopSession(at: now)
        XCTAssertEqual(rec?.durationSeconds ?? 0, 3600)

        // Reload from disk and verify persistence + weekly rollup
        let reloaded = StateStore(stateURL: stateURL, now: now)
        let week = reloaded.buildWeekSummary(endingOn: now)
        XCTAssertGreaterThan(week.habitCompletionPct, 0)
        XCTAssertEqual(week.totalSessionHours, 1.0, accuracy: 0.1)
        XCTAssertEqual(week.gymDays, 1)
        XCTAssertEqual(week.bestStreak, 1)
    }

    func testAddHabitSlugsNameAndPersists() throws {
        let (store, stateURL, tempDir) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let created = try store.addHabit(name: "Morning Walk")
        XCTAssertEqual(created.id, "morning-walk")
        XCTAssertEqual(created.name, "Morning Walk")
        XCTAssertEqual(created.emoji, "")
        XCTAssertFalse(created.blocked)
        XCTAssertEqual(store.state.habits.last?.id, "morning-walk")

        let reloaded = StateStore(stateURL: stateURL)
        XCTAssertEqual(reloaded.state.habits.last?.id, "morning-walk")
        XCTAssertEqual(reloaded.state.habits.last?.name, "Morning Walk")
    }

    func testAddHabitRejectsEmptyAndDuplicateNames() throws {
        let (store, _, tempDir) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        XCTAssertThrowsError(try store.addHabit(name: "   "))
        XCTAssertThrowsError(try store.addHabit(name: "gym"))
        XCTAssertThrowsError(try store.addHabit(name: "GYM"))
    }

    func testAddHabitDisambiguatesSlugCollisions() throws {
        let (store, _, tempDir) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let first = try store.addHabit(name: "Morning Walk")
        let second = try store.addHabit(name: "Morning-Walk")
        XCTAssertEqual(first.id, "morning-walk")
        XCTAssertEqual(second.id, "morning-walk-2")
    }

    func testRemoveHabitKeepsLogAndDropsSnapshot() throws {
        let (store, stateURL, tempDir) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = Date()
        _ = try store.addHabit(name: "Morning Walk")
        XCTAssertTrue(try store.toggleHabit(id: "morning-walk", at: now))
        try store.removeHabit(id: "morning-walk")

        XCTAssertFalse(store.state.habits.contains { $0.id == "morning-walk" })
        XCTAssertFalse(store.habitSnapshots(at: now).contains { $0.habit.id == "morning-walk" })
        let todayKey = StateStore.dateKey(for: now)
        XCTAssertTrue((store.state.habitLog[todayKey] ?? []).contains("morning-walk"))

        let reloaded = StateStore(stateURL: stateURL, now: now)
        XCTAssertFalse(reloaded.state.habits.contains { $0.id == "morning-walk" })
        XCTAssertTrue((reloaded.state.habitLog[todayKey] ?? []).contains("morning-walk"))
    }

    func testHeatmapIgnoresRemovedHabitLogIDs() throws {
        let (store, _, tempDir) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = Date()
        try store.healShoulder(at: now)
        _ = try store.addHabit(name: "Morning Walk")
        XCTAssertTrue(try store.toggleHabit(id: "gym", at: now))
        XCTAssertTrue(try store.toggleHabit(id: "morning-walk", at: now))

        let before = store.heatmap28(endingOn: now).last
        XCTAssertEqual(before?.completedCount, 2)
        XCTAssertEqual(before?.availableCount, 5)

        try store.removeHabit(id: "morning-walk")
        let after = store.heatmap28(endingOn: now).last
        XCTAssertEqual(after?.completedCount, 1)
        XCTAssertEqual(after?.availableCount, 4)

        let week = store.buildWeekSummary(endingOn: now)
        XCTAssertEqual(week.days.last?.completedCount, 1)
        XCTAssertFalse(week.perHabitPct.contains { $0.habit.id == "morning-walk" })
    }

    func testMissingScheduleBlocksDecodesToDefaults() throws {
        let json = #"{"settings":{"lat":1,"lon":2}}"#.data(using: .utf8)!
        let state = try JSONDecoder().decode(LCCState.self, from: json)
        XCTAssertEqual(state.scheduleBlocks, ScheduleBlock.defaults)
    }

    func testCustomScheduleBlocksRoundTrip() throws {
        let custom = ConditionsAndNudgeEngine.normalizedSchedule([
            ScheduleBlock(id: "work", name: "Work", detail: "Focus", startHour: 10, startMinute: 0, endHour: 0, endMinute: 0),
            ScheduleBlock(id: "rest", name: "Rest", detail: "Off", startHour: 18, startMinute: 15, endHour: 0, endMinute: 0),
        ])
        let state = LCCState(scheduleBlocks: custom)
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(LCCState.self, from: data)
        XCTAssertEqual(decoded.scheduleBlocks, custom)
    }

    func testNormalizedScheduleDerivesEndFromNextStart() {
        let raw = [
            ScheduleBlock(id: "b", name: "Second", detail: "later", startHour: 12, startMinute: 30, endHour: 0, endMinute: 0),
            ScheduleBlock(id: "a", name: "First", detail: "earlier", startHour: 9, startMinute: 0, endHour: 1, endMinute: 0),
        ]
        let normalized = ConditionsAndNudgeEngine.normalizedSchedule(raw)
        XCTAssertEqual(normalized.map(\.id), ["a", "b"])
        XCTAssertEqual(normalized[0].time, "09:00")
        XCTAssertEqual(normalized[0].endHour, 12)
        XCTAssertEqual(normalized[0].endMinute, 30)
        XCTAssertEqual(normalized[1].time, "12:30")
        XCTAssertEqual(normalized[1].endHour, 9)
        XCTAssertEqual(normalized[1].endMinute, 0)
    }

    func testCurrentBlockIndexUsesScheduleIncludingOvernightWrap() {
        let blocks = ScheduleBlock.defaults
        let afternoon = fortalezaDate(hour: 15, minute: 0)
        let afternoonIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: afternoon, blocks: blocks)
        XCTAssertEqual(blocks[afternoonIdx].id, "ai")

        let night = fortalezaDate(hour: 23, minute: 30)
        let nightIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: night, blocks: blocks)
        XCTAssertEqual(blocks[nightIdx].id, "sleep")

        let early = fortalezaDate(hour: 2, minute: 15)
        let earlyIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: early, blocks: blocks)
        XCTAssertEqual(blocks[earlyIdx].id, "sleep")
    }

    func testToggleUnknownHabitThrows() throws {
        let (store, _, tempDir) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        XCTAssertThrowsError(try store.toggleHabit(id: "missing-habit"))
        _ = try store.addHabit(name: "Morning Walk")
        try store.removeHabit(id: "morning-walk")
        XCTAssertThrowsError(try store.toggleHabit(id: "morning-walk"))
    }

    private func fortalezaDate(hour: Int, minute: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TideEngine.fortalezaTimeZone
        return cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: hour, minute: minute))!
    }

    private func makeTempStore() throws -> (StateStore, URL, URL) {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("lcc-habit-\(UUID().uuidString)")
        let stateURL = tempDir.appendingPathComponent("state.json")
        let store = StateStore(stateURL: stateURL)
        return (store, stateURL, tempDir)
    }
}
