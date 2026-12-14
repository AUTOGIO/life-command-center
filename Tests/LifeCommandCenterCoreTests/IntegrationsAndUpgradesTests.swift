import Foundation
import LifeCommandCenterCore
import XCTest

final class IntegrationsAndUpgradesTests: XCTestCase {
    func testFindKiteWindowsFiltersDaylightGustsAndTideAndMergesContiguous() throws {
        let settings = LCCSettings(minWindKt: 12.0, maxGustsKt: 22.0, maxTideM: 1.5, kiteStatus: .ready)
        let events = [
            TideEvent(iso: "2026-06-15T06:00", height: 0.8, type: "L"),
            TideEvent(iso: "2026-06-15T12:00", height: 2.0, type: "H"),
            TideEvent(iso: "2026-06-15T18:00", height: 0.9, type: "L"),
        ]
        let tideEngine = TideEngine(events: events)

        func pt(_ iso: String, wind: Double, gust: Double) throws -> WindHourlyPoint {
            let ms = try XCTUnwrap(TideEngine.isoToMs(iso))
            return WindHourlyPoint(
                timeISO: iso,
                timestamp: Date(timeIntervalSince1970: ms / 1000.0),
                speedKt: wind,
                gustsKt: gust,
                directionDeg: 95
            )
        }

        let forecast = try [
            pt("2026-06-15T05:00", wind: 16, gust: 20), // pre-dawn -> excluded
            pt("2026-06-15T07:00", wind: 15, gust: 19), // pass (tide ~0.9)
            pt("2026-06-15T08:00", wind: 16, gust: 20), // pass (tide ~1.1)
            pt("2026-06-15T12:00", wind: 16, gust: 20), // tide 2.0 > 1.5 -> excluded
            pt("2026-06-15T15:00", wind: 16, gust: 25), // gust 25 > 22 -> excluded
            pt("2026-06-15T16:00", wind: 14, gust: 19), // pass (tide ~1.2)
        ]

        let windows = ConditionsAndNudgeEngine.findKiteWindows(
            settings: settings,
            forecast: forecast,
            tideEngine: tideEngine
        )

        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(windows[0].hourCount, 2)
        XCTAssertEqual(windows[0].minWindKt, 15)
        XCTAssertEqual(windows[0].maxWindKt, 16)
        XCTAssertEqual(windows[0].directionLabel, "E")
        XCTAssertEqual(windows[1].hourCount, 1)
    }

    func testRemindersGroupByUrgency() throws {
        let cal = {
            var c = Calendar(identifier: .gregorian)
            c.timeZone = TideEngine.fortalezaTimeZone
            return c
        }()
        let now = try XCTUnwrap(StateStore.parseDateKey("2026-12-14"))
        let yesterday = cal.date(byAdding: .day, value: -1, to: now)!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!

        let items = [
            ReminderItem(id: "1", title: "Overdue Task", dueDate: yesterday, listName: "General"),
            ReminderItem(id: "2", title: "Today Task", dueDate: now, listName: "Home"),
            ReminderItem(id: "3", title: "Tomorrow Task", dueDate: tomorrow, listName: "Market"),
            ReminderItem(id: "4", title: "Completed Task", dueDate: now, listName: "General", isCompleted: true),
        ]

        let bands = RemindersBridge.groupByUrgency(items, at: now)
        XCTAssertEqual(bands.map(\.kind), [.overdue, .today, .upcoming])
        XCTAssertEqual(bands[0].items.map(\.title), ["Overdue Task"])
        XCTAssertEqual(bands[1].items.map(\.title), ["Today Task"])
        XCTAssertEqual(bands[2].items.map(\.title), ["Tomorrow Task"])
    }

    func testPulseBridgeLoadsSnapshotAndDetectsFinanceSensitivity() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("lcc-pulse-\(UUID().uuidString)")
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let statusURL = tempDir.appendingPathComponent("status.json")
        let briefURL = tempDir.appendingPathComponent("DAILY_BRIEF.md")

        let statusJSON = """
        {
          "generatedAt": "2026-12-14T09:30:08+00:00",
          "metrics": { "localGit": 2, "attention": 1, "portfolio": 10 },
          "projects": [
            { "name": "life-command-center", "branch": "main", "state": "attention", "changes": 4 },
            { "name": "apple-native-lab", "branch": "main", "state": "clean", "changes": 0 }
          ],
          "automations": []
        }
        """
        try statusJSON.write(to: statusURL, atomically: true, encoding: .utf8)
        try "# Daily Brief — Monday, December 14 2026\n> Generated at 06:30\n".write(to: briefURL, atomically: true, encoding: .utf8)

        let summary = try XCTUnwrap(PulseBridge.load(statusURL: statusURL, briefURL: briefURL))
        XCTAssertEqual(summary.localGit, 2)
        XCTAssertEqual(summary.attentionCount, 1)
        XCTAssertEqual(summary.attentionRepos.first?.name, "life-command-center")
        XCTAssertEqual(summary.briefTitle, "Daily Brief — Monday, December 14 2026")
        XCTAssertFalse(summary.isStale)

        XCTAssertTrue(PulseBridge.isFinanceSensitive("21_controle-financeiro-2026"))
        XCTAssertTrue(PulseBridge.isFinanceSensitive("financas-2026"))
        XCTAssertFalse(PulseBridge.isFinanceSensitive("life-command-center"))
    }

    func testObsidianDailyExporterIsIdempotentAndRedactsFinance() throws {
        let fm = FileManager.default
        let vaultDir = fm.temporaryDirectory.appendingPathComponent("lcc-vault-\(UUID().uuidString)")
        try fm.createDirectory(at: vaultDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: vaultDir) }

        let now = try XCTUnwrap(StateStore.parseDateKey("2026-12-14"))
        let dateKey = StateStore.dateKey(for: now)
        var state = LCCState()
        state.habitLog[dateKey] = ["gym"]
        state.dailyMood[dateKey] = "🔥"
        state.dailyNotes[dateKey] = "Great morning session"
        state.sessions = [
            SessionRecord(projectId: 1, projectName: "life-command-center", dateKey: dateKey, durationSeconds: 3600, startedAt: now, endedAt: now),
            SessionRecord(projectId: 2, projectName: "21_controle-financeiro-2026", dateKey: dateKey, durationSeconds: 1800, startedAt: now, endedAt: now),
        ]

        let verdict = ConditionsVerdict(
            state: .go, headline: "KITE", badgeText: "GO KITE", reason: "15 kt E",
            kiteReady: true, windOk: true, gustsOk: true, tideOk: true
        )

        let first = try ObsidianDailyExporter.exportDay(
            state: state, verdict: verdict, wind: nil, tide: nil, date: now, vaultURL: vaultDir
        )
        XCTAssertTrue(first.wrote)
        let content1 = try String(contentsOf: first.url, encoding: .utf8)
        XCTAssertTrue(content1.contains("## Life Command Center"))
        XCTAssertTrue(content1.contains("life-command-center (60m)"))
        XCTAssertFalse(content1.contains("controle-financeiro"))

        // Second export updates in place without duplicating header
        state.dailyNotes[dateKey] = "Updated note"
        _ = try ObsidianDailyExporter.exportDay(
            state: state, verdict: verdict, wind: nil, tide: nil, date: now, vaultURL: vaultDir
        )
        let content2 = try String(contentsOf: first.url, encoding: .utf8)
        let headerCount = content2.components(separatedBy: ObsidianDailyExporter.sectionHeader).count - 1
        XCTAssertEqual(headerCount, 1)
        XCTAssertTrue(content2.contains("Updated note"))
    }

    func testLegacySettingsDecodeAndStartPulseRepoSession() throws {
        let legacyJSON = """
        {
          "lat": -7.115,
          "lon": -34.863,
          "minWindKt": 11.0,
          "maxGustsKt": 25.0,
          "maxTideM": 1.7,
          "shoulderDaysLeft": 2,
          "kiteStatus": "ready"
        }
        """
        let decoded = try JSONDecoder().decode(LCCSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.minWindKt, 11.0)
        XCTAssertFalse(decoded.enableKiteNotifications)

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("lcc-repo-sess-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempDir) }
        let store = StateStore(stateURL: tempDir.appendingPathComponent("state.json"))

        let proj = try store.startOrLinkPulseRepoSession(repoName: "apple-native-lab", priority: .high)
        XCTAssertEqual(proj.sourceRepo, "apple-native-lab")
        XCTAssertEqual(store.state.activeSession?.projectId, proj.id)
    }

    func testRemindersGroupByListOrdersPrimaryAndFiltersEmptySecondary() {
        let items = [
            ReminderItem(id: "1", title: "Buy coffee", dueDate: nil, listName: "Supermarket"),
            ReminderItem(id: "2", title: "Dentist", dueDate: Date(), listName: "To Do"),
            ReminderItem(id: "3", title: "Fix Mac", dueDate: nil, listName: "Computer"),
            ReminderItem(id: "4", title: "Veggies", dueDate: nil, listName: "Groceries"),
            ReminderItem(id: "5", title: "Done item", dueDate: nil, listName: "Home", isCompleted: true),
        ]
        let available = ["To Do", "Appointments", "Computer", "Supermarket", "Home", "Personal", "Groceries", "Barbecue"]

        let defaultDivs = RemindersBridge.groupByList(items, availableListNames: available, includeEmptySecondaryLists: false)
        XCTAssertEqual(defaultDivs.map(\.title), ["To Do", "Appointments", "Computer", "Supermarket", "Home", "Groceries"])
        XCTAssertEqual(defaultDivs.first(where: { $0.title == "Home" })?.items.count, 0)
        XCTAssertEqual(defaultDivs.first(where: { $0.title == "Supermarket" })?.items.map(\.title), ["Buy coffee"])

        let allDivs = RemindersBridge.groupByList(items, availableListNames: available, includeEmptySecondaryLists: true)
        XCTAssertEqual(allDivs.map(\.title), ["To Do", "Appointments", "Computer", "Supermarket", "Home", "Barbecue", "Groceries", "Personal"])
    }
}
