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

    func testRemindersFocusHighlights() throws {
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
            ReminderItem(id: "4", title: "High Undated", dueDate: nil, listName: "To Do", priority: 1),
            ReminderItem(id: "5", title: "Today High", dueDate: now, listName: "To Do", priority: 1),
            ReminderItem(id: "6", title: "Completed Today", dueDate: now, listName: "General", isCompleted: true),
        ]

        let focus = RemindersBridge.focusHighlights(items, at: now)

        // URGENT = overdue OR high priority (undated high + today-high both qualify).
        XCTAssertEqual(Set(focus.urgent.map(\.title)), ["Overdue Task", "High Undated", "Today High"])
        // TODAY excludes anything already URGENT (so "Today High" is not duplicated) and excludes completed.
        XCTAssertEqual(focus.today.map(\.title), ["Today Task"])
        XCTAssertEqual(focus.urgentCount, 3)
        XCTAssertEqual(focus.todayCount, 1)
        XCTAssertFalse(focus.isEmpty)
    }

    func testRemindersFocusHighlightsEmpty() throws {
        let now = try XCTUnwrap(StateStore.parseDateKey("2026-12-14"))
        let empty = RemindersBridge.focusHighlights([], at: now)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.urgentCount, 0)
        XCTAssertEqual(empty.todayCount, 0)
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

    func testRemindersGroupByListOmitsDeletedPrimaryLists() {
        let items = [
            ReminderItem(id: "1", title: "Buy coffee", dueDate: nil, listName: "Supermarket"),
            ReminderItem(id: "2", title: "Dentist", dueDate: Date(), listName: "To Do"),
        ]
        let available = ["To Do", "Appointments", "Computer", "Supermarket"]

        let divs = RemindersBridge.groupByList(items, availableListNames: available)
        XCTAssertEqual(divs.map(\.title), ["To Do", "Appointments", "Computer", "Supermarket"])
        XCTAssertFalse(divs.contains(where: { $0.title == "Home" }))
    }

    func testRemindersGroupByListKeepsPrimaryOrderForRemainingLists() {
        let items = [
            ReminderItem(id: "1", title: "Call clinic", dueDate: nil, listName: "Appointments"),
        ]
        let available = ["Home", "Appointments", "To Do"]

        let divs = RemindersBridge.groupByList(items, availableListNames: available)
        XCTAssertEqual(divs.map(\.title), ["To Do", "Appointments", "Home"])
        XCTAssertTrue(divs.allSatisfy(\.isPrimary))
    }

    func testRemindersGroupByListKeepsPrimaryWithItemsWhenMissingFromAvailableNames() {
        let items = [
            ReminderItem(id: "1", title: "Water plants", dueDate: nil, listName: "Home"),
        ]
        let available = ["To Do", "Appointments", "Computer", "Supermarket"]

        let divs = RemindersBridge.groupByList(items, availableListNames: available)
        XCTAssertEqual(divs.map(\.title), ["To Do", "Appointments", "Computer", "Supermarket", "Home"])
        XCTAssertEqual(divs.first(where: { $0.title == "Home" })?.items.map(\.title), ["Water plants"])
    }

    func testRemindersGroupByListRevealsCreatedEmptySecondaryListWithoutShowingAllEmpty() {
        let items: [ReminderItem] = []
        let available = ["To Do", "Home", "Travel", "Personal"]

        let hidden = RemindersBridge.groupByList(
            items,
            availableListNames: available,
            includeEmptySecondaryLists: false
        )
        XCTAssertEqual(hidden.map(\.title), ["To Do", "Home"])
        XCTAssertFalse(hidden.contains(where: { $0.title == "Travel" }))

        let revealed = RemindersBridge.groupByList(
            items,
            availableListNames: available,
            includeEmptySecondaryLists: false,
            revealedEmptyListIDs: ["travel"]
        )
        XCTAssertEqual(revealed.map(\.title), ["To Do", "Home", "Travel"])
        XCTAssertFalse(revealed.contains(where: { $0.title == "Personal" }))
    }

    func testValidatedNewListNameRejectsEmptyAndDuplicateNames() throws {
        XCTAssertThrowsError(try RemindersBridge.validatedNewListName("   ", existingNames: ["To Do"]))
        XCTAssertThrowsError(try RemindersBridge.validatedNewListName("to do", existingNames: ["To Do"]))
        XCTAssertEqual(
            try RemindersBridge.validatedNewListName("  Travel  ", existingNames: ["To Do", "Home"]),
            "Travel"
        )
    }

    func testNativeAppsBridgeScansCatalogFiltersAndCategorizes() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("lcc-my-apps-\(UUID().uuidString)")
        try fm.createDirectory(at: root.appendingPathComponent("Daily Pulse.app"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("LifeCommandCenter.app"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Financas2026.app"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("launchers"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try "#!/bin/zsh\n".write(to: root.appendingPathComponent("launchers/gmc-logo-3d.command"), atomically: true, encoding: .utf8)
        try "#!/bin/zsh\n".write(to: root.appendingPathComponent("launchers/notebook-3d.command"), atomically: true, encoding: .utf8)
        try "#!/bin/zsh\n".write(to: root.appendingPathComponent("bin/life-cc"), atomically: true, encoding: .utf8)
        try "#!/bin/zsh\n".write(to: root.appendingPathComponent("bin/tensor-matmul-bench"), atomically: true, encoding: .utf8)
        try "#!/bin/zsh\n".write(to: root.appendingPathComponent("bin/financas"), atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.appendingPathComponent("bin/life-cc").path)
        try "Generated by install-my-apps.sh on 2026-12-14 15:51. Do not edit by hand.\n"
            .write(to: root.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        defer { try? fm.removeItem(at: root) }

        let catalog = NativeAppsBridge.scanCatalog(in: root)
        XCTAssertFalse(catalog.contains(where: { $0.name == "LifeCommandCenter" }))
        // Cleanup 2026-12-23: life-cc, bench/tensor, CLI-duplicate and
        // internal-component cards hidden (binaries untouched); only
        // top-level cards Eddie opens directly stay.
        XCTAssertEqual(Set(catalog.map(\.name)), ["Daily Pulse", "Financas2026", "gmc-logo-3d"])
        XCTAssertFalse(catalog.contains(where: { $0.name == "life-cc" }))
        XCTAssertFalse(catalog.contains(where: { $0.name == "tensor-matmul-bench" }))
        XCTAssertFalse(catalog.contains(where: { $0.name == "financas" }))
        XCTAssertFalse(catalog.contains(where: { $0.name == "notebook-3d" }))
        XCTAssertEqual(catalog.first(where: { $0.name == "Daily Pulse" })?.kind, .app)
        XCTAssertEqual(catalog.first(where: { $0.name == "gmc-logo-3d" })?.kind, .launcher)
        XCTAssertEqual(catalog.first(where: { $0.name == "Daily Pulse" })?.category, .dailyOps)
        XCTAssertEqual(catalog.first(where: { $0.name == "Financas2026" })?.category, .finance)
        XCTAssertTrue(catalog.first(where: { $0.name == "Financas2026" })?.isFinanceLauncher == true)
        XCTAssertEqual(catalog.first(where: { $0.name == "gmc-logo-3d" })?.category, .metal3D)

        let appsOnly = NativeAppsBridge.scanInstalled(in: root)
        XCTAssertEqual(Set(appsOnly.map(\.name)), ["Daily Pulse", "Financas2026"])

        let filtered = NativeAppsBridge.filter(catalog, query: "pulse")
        XCTAssertEqual(filtered.map(\.name), ["Daily Pulse"])
        XCTAssertEqual(NativeAppsBridge.resolve(name: "Daily Pulse", in: catalog)?.name, "Daily Pulse")
        XCTAssertEqual(NativeAppsBridge.lastInstallStamp(readmeURL: root.appendingPathComponent("README.md")), "2026-12-14 15:51")

        let groups = NativeAppsBridge.grouped(catalog)
        XCTAssertEqual(groups.map(\.category), [.dailyOps, .metal3D, .finance])
    }

    func testCockpitPinsRecentsAndLegacyStateDecode() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("lcc-cockpit-state-\(UUID().uuidString)")
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let legacyURL = tempDir.appendingPathComponent("legacy.json")
        let legacyJSON = """
        {
          "settings": { "lat": -7.115, "lon": -34.863, "minWindKt": 10, "maxGustsKt": 24, "maxTideM": 1.6, "shoulderDaysLeft": 0, "kiteStatus": "ready" },
          "habits": [],
          "habitLog": {},
          "projects": [],
          "nextProjectId": 1,
          "sessions": [],
          "dailyMood": {},
          "dailyNotes": {}
        }
        """
        try legacyJSON.write(to: legacyURL, atomically: true, encoding: .utf8)
        let decoded = try JSONDecoder().decode(LCCState.self, from: Data(contentsOf: legacyURL))
        XCTAssertTrue(decoded.cockpitPinnedIDs.isEmpty)
        XCTAssertTrue(decoded.cockpitRecentIDs.isEmpty)

        let store = StateStore(stateURL: tempDir.appendingPathComponent("state.json"))
        try store.toggleCockpitPin(id: "/tmp/Daily Pulse.app")
        try store.recordCockpitOpen(id: "/tmp/BEATS.app")
        try store.recordCockpitOpen(id: "/tmp/Daily Pulse.app")
        XCTAssertEqual(store.state.cockpitPinnedIDs, ["/tmp/Daily Pulse.app"])
        XCTAssertEqual(store.state.cockpitRecentIDs, ["/tmp/Daily Pulse.app", "/tmp/BEATS.app"])
        try store.toggleCockpitPin(id: "/tmp/Daily Pulse.app")
        XCTAssertTrue(store.state.cockpitPinnedIDs.isEmpty)
    }
}
