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
}
