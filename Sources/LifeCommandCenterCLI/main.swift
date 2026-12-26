import Foundation
import LifeCommandCenterCore

private struct CLIArgs {
    var command: String = "help"
    var subArgs: [String] = []
    var json: Bool = false
    var offline: Bool = false
    var statePath: String?
    var dateKey: String?
    var priority: ProjectPriority = .medium
    var listName: String?
    var dueDateKey: String?
    var vaultPath: String?
    var dryRun: Bool = false
    var byList: Bool = false
}

private func parseArgs(_ args: [String]) -> CLIArgs {
    var parsed = CLIArgs()
    var positional: [String] = []
    var i = 1
    while i < args.count {
        let arg = args[i]
        switch arg {
        case "--json":
            parsed.json = true
        case "--offline":
            parsed.offline = true
        case "--dry-run":
            parsed.dryRun = true
        case "--by-list":
            parsed.byList = true
        case "--state-path":
            if i + 1 < args.count {
                parsed.statePath = args[i + 1]
                i += 1
            }
        case "--date":
            if i + 1 < args.count {
                parsed.dateKey = args[i + 1]
                i += 1
            }
        case "--priority":
            if i + 1 < args.count {
                parsed.priority = ProjectPriority(rawValue: args[i + 1].lowercased()) ?? .medium
                i += 1
            }
        case "--list":
            if i + 1 < args.count {
                parsed.listName = args[i + 1]
                i += 1
            }
        case "--due":
            if i + 1 < args.count {
                parsed.dueDateKey = args[i + 1]
                i += 1
            }
        case "--vault-path":
            if i + 1 < args.count {
                parsed.vaultPath = args[i + 1]
                i += 1
            }
        case "-h", "--help", "help":
            parsed.command = "help"
            return parsed
        default:
            positional.append(arg)
        }
        i += 1
    }
    if let first = positional.first {
        parsed.command = first.lowercased()
        parsed.subArgs = Array(positional.dropFirst())
    }
    return parsed
}

private func printUsage() {
    print(
        """
        life-cc — Apple-native CLI for Life Command Center (macOS 26 / Swift 6.2)

        USAGE:
          life-cc <command> [subcommands] [options]

        COMMANDS:
          life-cc status                                  Today block, nudge, kite verdict, habits & tide
          life-cc kite                                    Live wind + DNPVN tide + GO KITE / GYM verdict
          life-cc windows                                 Next 48h daylight kite windows (wind + tide aligned)
          life-cc tide [--date YYYY-MM-DD]                DNPVN tide level, trend, and next extremes
          life-cc pulse                                   ProjectPulse repo attention + Daily Brief metadata
          life-cc apps                                    List my-apps companions (apps, launchers, CLI tools)
          life-cc open <name>                             Launch a companion app, launcher, or CLI tool
          life-cc reminders [lists | add <title> | done <id> | create-list <name> | delete-list <name>]
                                                  List, group by list, add, complete, create list, or remove empty list
          life-cc habits [toggle <id> | add <name> | remove <id>]
                                                  List, toggle, add, or remove habits
          life-cc projects [add <name> | remove <id>]     List, add, or remove AI projects
          life-cc session [start <id> | stop | status]    Track deep-work AI session timer
          life-cc shoulder [minus | heal | set <days>]    Manage shoulder recovery countdown
          life-cc week                                    Real 7-day habit, session, and kite/gym summary
          life-cc export-daily [--dry-run]                Export today's summary to Obsidian 31_work-vault
          life-cc help                                    Show this help text

        OPTIONS:
          --state-path <path>   Override state.json location
          --offline             Skip Open-Meteo network fetch (use DNPVN tide only)
          --priority <level>    Project priority for `projects add` (high|medium|low)
          --list <name>         Reminders list name for `reminders add`
          --due <YYYY-MM-DD>    Due date for `reminders add`
          --vault-path <path>   Override Obsidian 31_work-vault path for `export-daily`
          --dry-run             Preview without writing files
          --json                Emit JSON output
        """
    )
}

private func emitJSON<T: Encodable>(_ value: T) throws {
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    enc.dateEncodingStrategy = .iso8601
    let data = try enc.encode(value)
    print(String(data: data, encoding: .utf8) ?? "{}")
}

private func runCLI() async throws {
    let opts = parseArgs(CommandLine.arguments)
    if opts.command == "help" {
        printUsage()
        return
    }

    let stateURL = opts.statePath.map { URL(fileURLWithPath: $0) }
    let store = StateStore(stateURL: stateURL)

    switch opts.command {
    case "status":
        let engine = try? TideEngine.loadDefault()
        let tide = engine?.tide()
        let wind: WindCurrent? = opts.offline ? nil : (try? await WeatherService().fetchCurrentWind(
            lat: store.state.settings.lat,
            lon: store.state.settings.lon
        ))
        let pulse = PulseBridge.load()
        let verdict = ConditionsAndNudgeEngine.evaluateConditions(settings: store.state.settings, wind: wind, tide: tide)
        let blocks = ConditionsAndNudgeEngine.normalizedSchedule(store.state.scheduleBlocks)
        let blockIdx = ConditionsAndNudgeEngine.currentBlockIndex(blocks: blocks)
        let block = blocks.indices.contains(blockIdx) ? blocks[blockIdx] : nil
        let nudge = ConditionsAndNudgeEngine.buildNudge(state: store.state, verdict: verdict, pulse: pulse)
        let habits = store.habitSnapshots()

        if opts.json {
            struct Payload: Encodable {
                let dateKey: String
                let currentBlock: String
                let nudge: String
                let verdict: String
                let reason: String
                let shoulderDaysLeft: Int
                let kiteStatus: String
                let tideHeightM: Double?
                let tideEstimated: Bool
                let windKt: Double?
                let habitsDoneToday: [String]
                let pulseAttentionCount: Int?
            }
            let payload = Payload(
                dateKey: StateStore.dateKey(),
                currentBlock: block.map { "\($0.time) \($0.name)" } ?? "Free",
                nudge: nudge.message,
                verdict: verdict.badgeText,
                reason: verdict.reason,
                shoulderDaysLeft: store.state.settings.shoulderDaysLeft,
                kiteStatus: store.state.settings.kiteStatus.rawValue,
                tideHeightM: tide.map { ($0.height * 100).rounded() / 100 },
                tideEstimated: tide?.isEstimated ?? false,
                windKt: wind?.speedKt,
                habitsDoneToday: habits.filter(\.doneToday).map { $0.habit.id },
                pulseAttentionCount: pulse?.attentionCount
            )
            try emitJSON(payload)
        } else {
            print("GIOVANNINI :: LIFE_OS  (\(StateStore.dateKey()))")
            if let block {
                print("Block:    \(block.icon) \(block.time) \(block.name) — \(block.detail)")
            }
            print("Nudge:    \(nudge.icon) \(nudge.message)")
            print("Verdict:  [\(verdict.badgeText)] \(verdict.reason)")
            print("Shoulder: \(store.state.settings.shoulderDaysLeft)d left | Kite: \(store.state.settings.kiteStatus.label)")
            if let tide {
                let est = tide.isEstimated ? " [est]" : ""
                print("Tide:     \(tide.formattedHeight) (\(tide.trend.label) \(tide.trend.arrow))\(est)")
            }
            if let wind {
                print("Wind:     \(wind.speedKt) kt \(wind.directionLabel) (gusts \(wind.gustsKt) kt, \(Int(wind.temperatureC))°C)")
            }
            if let pulse {
                let staleFlag = pulse.isStale ? " [stale]" : ""
                print("Pulse:    \(pulse.attentionCount) repo(s) need attention / \(pulse.localGit) local\(staleFlag)")
            }
            print("Habits:")
            for snap in habits {
                let mark = snap.habit.blocked ? "BLOCKED" : (snap.doneToday ? "DONE" : "OPEN")
                print("  - [\(mark)] \(snap.habit.name) (streak: \(snap.streakDays)d)")
            }
            if let active = store.state.activeSession {
                let mins = Int(Date().timeIntervalSince(active.startedAt) / 60)
                print("Session:  Active -> \(active.projectName) (\(mins)m)")
            }
        }

    case "kite":
        let engine = try TideEngine.loadDefault()
        let tide = engine.tide()
        let wind: WindCurrent? = opts.offline ? nil : (try? await WeatherService().fetchCurrentWind(
            lat: store.state.settings.lat,
            lon: store.state.settings.lon
        ))
        let verdict = ConditionsAndNudgeEngine.evaluateConditions(settings: store.state.settings, wind: wind, tide: tide)
        if opts.json {
            struct KitePayload: Encodable {
                let headline: String
                let badge: String
                let reason: String
                let windKt: Double?
                let gustsKt: Double?
                let direction: String?
                let temperatureC: Double?
                let tideHeightM: Double?
                let tideTrend: String?
                let tideEstimated: Bool
            }
            try emitJSON(KitePayload(
                headline: verdict.headline,
                badge: verdict.badgeText,
                reason: verdict.reason,
                windKt: wind?.speedKt,
                gustsKt: wind?.gustsKt,
                direction: wind?.directionLabel,
                temperatureC: wind?.temperatureC,
                tideHeightM: tide.map { ($0.height * 100).rounded() / 100 },
                tideTrend: tide?.trend.rawValue,
                tideEstimated: tide?.isEstimated ?? false
            ))
        } else {
            print("\(verdict.headline) · [\(verdict.badgeText)]")
            print("Reason: \(verdict.reason)")
            if let wind {
                print("Wind:   \(wind.speedKt) kt \(wind.directionLabel) (gusts \(wind.gustsKt) kt, \(Int(wind.temperatureC))°C)")
            } else {
                print("Wind:   offline / unavailable")
            }
            if let tide {
                let est = tide.isEstimated ? " [est]" : ""
                print("Tide:   \(tide.formattedHeight) \(tide.trend.label) \(tide.trend.arrow)\(est)")
            }
        }

    case "windows":
        let engine = try TideEngine.loadDefault()
        let forecast: [WindHourlyPoint] = opts.offline ? [] : (try await WeatherService().fetch48hWind(
            lat: store.state.settings.lat,
            lon: store.state.settings.lon
        ))
        let windows = ConditionsAndNudgeEngine.findKiteWindows(
            settings: store.state.settings,
            forecast: forecast,
            tideEngine: engine
        )
        if opts.json {
            try emitJSON(windows)
        } else if windows.isEmpty {
            print(opts.offline ? "Offline mode: skipped 48h wind fetch." : "No qualifying daylight kite windows in the next 48 hours.")
        } else {
            let fmt = DateFormatter()
            fmt.timeZone = TideEngine.fortalezaTimeZone
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "EEE MM-dd HH:mm"
            let endFmt = DateFormatter()
            endFmt.timeZone = TideEngine.fortalezaTimeZone
            endFmt.locale = Locale(identifier: "en_US_POSIX")
            endFmt.dateFormat = "HH:mm"
            print("Next 48h Daylight Kite Windows:")
            for w in windows {
                print("  - \(fmt.string(from: w.start))–\(endFmt.string(from: w.end)) | \(w.minWindKt)–\(w.maxWindKt) kt \(w.directionLabel) (gust \(w.maxGustKt) kt) | Tide \(String(format: "%.2f", w.minTideM))–\(String(format: "%.2f", w.maxTideM))m")
            }
        }

    case "apps":
        let items = NativeAppsBridge.scanCatalog()
        if opts.json {
            try emitJSON(items)
        } else {
            print("my-apps companions: \(items.count)")
            for group in NativeAppsBridge.grouped(items) {
                print("\(group.category.title):")
                for item in group.items {
                    let flag = item.isInstalled ? "ok" : "missing"
                    print("  - [\(item.kind.label)] \(item.name) (\(flag))")
                }
            }
        }

    case "open":
        let name = opts.subArgs.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw LCCError.invalidData("Usage: life-cc open <name>")
        }
        let items = NativeAppsBridge.scanCatalog()
        guard let item = NativeAppsBridge.resolve(name: name, in: items) else {
            throw LCCError.missingResource("No companion named \(name)")
        }
        try NativeAppsBridge.launch(item)
        if opts.json {
            try emitJSON(item)
        } else {
            print("Opened \(item.name) [\(item.kind.label)]")
        }

    case "pulse":
        guard let pulse = PulseBridge.load() else {
            throw LCCError.missingResource("Could not load ProjectPulse status.json")
        }
        if opts.json {
            try emitJSON(pulse)
        } else {
            let stale = pulse.isStale ? " [STALE]" : " [TODAY]"
            print("ProjectPulse\(stale) · generatedAt=\(pulse.generatedAt)")
            print("Repos: \(pulse.localGit) local git · \(pulse.attentionCount) attention · \(pulse.portfolioCount) portfolio")
            if let briefTitle = pulse.briefTitle {
                print("Daily Brief: \(briefTitle) (\(pulse.briefGeneratedAt ?? ""))")
            }
            if pulse.attentionRepos.isEmpty {
                print("All repos clean.")
            } else {
                for repo in pulse.attentionRepos {
                    print("  - [\(repo.kind)] \(repo.name) (\(repo.branch)): \(repo.changes) change(s)")
                }
            }
        }

    case "reminders":
        let bridge = RemindersBridge()
        var stateAccess = bridge.accessState()
        if stateAccess == .notDetermined {
            _ = await bridge.requestAccess()
            stateAccess = bridge.accessState()
        }
        guard stateAccess == .authorized else {
            throw LCCError.invalidData("Reminders access not authorized (\(stateAccess.rawValue)). Grant access in System Settings -> Privacy & Security -> Reminders.")
        }

        let action = opts.subArgs.first?.lowercased() ?? "list"
        switch action {
        case "add":
            let title = opts.subArgs.dropFirst().joined(separator: " ")
            let dueDate = opts.dueDateKey.flatMap { StateStore.parseDateKey($0) }
            let created = try bridge.createReminder(
                title: title,
                listName: opts.listName,
                dueDate: dueDate,
                includeTime: false
            )
            if opts.json {
                try emitJSON(created)
            } else {
                print("Created reminder [\(created.listName)]: \(created.title)")
            }
        case "done":
            guard opts.subArgs.count >= 2 else {
                throw LCCError.invalidData("Usage: life-cc reminders done <identifier>")
            }
            try bridge.completeReminder(identifier: opts.subArgs[1])
            print("Completed reminder \(opts.subArgs[1])")
        case "create-list":
            let name = opts.subArgs.dropFirst().joined(separator: " ")
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw LCCError.invalidData("Usage: life-cc reminders create-list <name>")
            }
            let created = try bridge.createList(named: name)
            print("Created list '\(created)'")
        case "delete-list":
            let name = opts.subArgs.dropFirst().joined(separator: " ")
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw LCCError.invalidData("Usage: life-cc reminders delete-list <name>")
            }
            let deleted = try await bridge.deleteEmptyList(named: name)
            print(deleted ? "Deleted empty list '\(name)'" : "List '\(name)' not found")
        case "lists":
            let all = await bridge.fetchAllIncompleteReminders()
            let divisions = RemindersBridge.groupByList(all, availableListNames: bridge.availableListNames())
            if opts.json {
                try emitJSON(divisions)
            } else {
                for div in divisions {
                    print("\(div.title) (\(div.items.count)):")
                    for r in div.items {
                        print("  - [\(r.id)] \(r.title)")
                    }
                }
            }
        default:
            if opts.byList {
                let all = await bridge.fetchAllIncompleteReminders()
                let divisions = RemindersBridge.groupByList(all, availableListNames: bridge.availableListNames())
                if opts.json {
                    try emitJSON(divisions)
                } else {
                    for div in divisions {
                        print("\(div.title) (\(div.items.count)):")
                        for r in div.items {
                            print("  - [\(r.id)] \(r.title)")
                        }
                    }
                }
            } else {
                let items = await bridge.fetchOpenReminders()
                if opts.json {
                    try emitJSON(items)
                } else {
                    let bands = RemindersBridge.groupByUrgency(items)
                    if bands.isEmpty {
                        print("No open reminders in range.")
                    } else {
                        for band in bands {
                            print("\(band.kind.title):")
                            for r in band.items {
                                print("  - [\(r.id)] \(r.title) (\(r.detailLabel()))")
                            }
                        }
                    }
                }
            }
        }

    case "export-daily":
        let targetDate = opts.dateKey.flatMap { StateStore.parseDateKey($0) } ?? Date()
        let engine = try? TideEngine.loadDefault()
        let tide = engine?.tide(at: targetDate)
        let wind: WindCurrent? = opts.offline ? nil : (try? await WeatherService().fetchCurrentWind(
            lat: store.state.settings.lat,
            lon: store.state.settings.lon
        ))
        let verdict = ConditionsAndNudgeEngine.evaluateConditions(settings: store.state.settings, wind: wind, tide: tide)
        let vaultURL = opts.vaultPath.map { URL(fileURLWithPath: $0) }
        let res = try ObsidianDailyExporter.exportDay(
            state: store.state,
            verdict: verdict,
            wind: wind,
            tide: tide,
            date: targetDate,
            vaultURL: vaultURL,
            dryRun: opts.dryRun
        )
        if opts.json {
            struct ExportPayload: Encodable {
                let path: String
                let wrote: Bool
                let sectionMarkdown: String
            }
            try emitJSON(ExportPayload(path: res.url.path, wrote: res.wrote, sectionMarkdown: res.sectionMarkdown))
        } else {
            print(res.sectionMarkdown)
            print(res.wrote ? "\n[+] Exported to \(res.url.path)" : "\n[dry run] Would write to \(res.url.path)")
        }

    case "tide":
        let engine = try TideEngine.loadDefault()
        let targetDateKey = opts.dateKey ?? StateStore.dateKey()
        let targetDate = opts.dateKey.flatMap { StateStore.parseDateKey($0) } ?? Date()
        let current = engine.tide(at: targetDate)
        let next4 = engine.nextExtremes(after: targetDate, count: 4)
        let dayEvents = engine.events(on: targetDateKey)

        if opts.json {
            struct TideOut: Encodable {
                let currentHeightM: Double?
                let currentTrend: String?
                let isEstimated: Bool
                let dateKey: String
                let dayEvents: [TideEvent]
                let nextExtremes: [TideEvent]
            }
            try emitJSON(TideOut(
                currentHeightM: current.map { ($0.height * 100).rounded() / 100 },
                currentTrend: current?.trend.rawValue,
                isEstimated: current?.isEstimated ?? false,
                dateKey: targetDateKey,
                dayEvents: dayEvents,
                nextExtremes: next4
            ))
        } else {
            if let current {
                let est = current.isEstimated ? " [EST post-2026]" : ""
                print("Porto de Cabedelo (DNPVN): \(current.formattedHeight) \(current.trend.label) \(current.trend.arrow)\(est)")
            }
            if !dayEvents.isEmpty {
                print("Events on \(targetDateKey):")
                for ev in dayEvents {
                    print("  - \(ev.iso.suffix(5))  \(ev.type == "H" ? "High" : "Low ")  \(String(format: "%.2f", ev.height))m")
                }
            }
            print("Next extremes:")
            for ev in next4 {
                print("  -> \(ev.iso)  \(ev.type == "H" ? "High" : "Low ")  \(String(format: "%.2f", ev.height))m")
            }
        }

    case "habits":
        let habitAction = opts.subArgs.first ?? "list"
        if habitAction == "toggle" {
            guard opts.subArgs.count >= 2 else {
                throw LCCError.invalidData("Usage: life-cc habits toggle <id>")
            }
            let id = opts.subArgs[1]
            let done = try store.toggleHabit(id: id)
            print("Habit '\(id)' -> \(done ? "DONE" : "OPEN")")
        } else if habitAction == "add" {
            let name = opts.subArgs.dropFirst().joined(separator: " ")
            let created = try store.addHabit(name: name)
            print("Added habit \(created.id): \(created.name)")
        } else if habitAction == "remove" {
            guard opts.subArgs.count >= 2 else {
                throw LCCError.invalidData("Usage: life-cc habits remove <id>")
            }
            let id = opts.subArgs[1]
            try store.removeHabit(id: id)
            print("Removed habit \(id)")
        }
        let snaps = store.habitSnapshots()
        if opts.json {
            try emitJSON(snaps.map {
                [
                    "id": $0.habit.id,
                    "name": $0.habit.name,
                    "done_today": "\($0.doneToday)",
                    "blocked": "\($0.habit.blocked)",
                    "streak_days": "\($0.streakDays)",
                ]
            })
        } else {
            for snap in snaps {
                let flag = snap.habit.blocked ? "BLOCKED" : (snap.doneToday ? "DONE" : "OPEN")
                print("\(snap.habit.id)\t[\(flag)]\t\(snap.habit.name)\tstreak=\(snap.streakDays)d")
            }
        }

    case "projects":
        let action = opts.subArgs.first ?? "list"
        if action == "add" {
            let name = opts.subArgs.dropFirst().joined(separator: " ")
            let created = try store.addProject(name: name, priority: opts.priority)
            print("Added project #\(created.id): \(created.name) [\(created.priority.rawValue)]")
        } else if action == "remove", opts.subArgs.count >= 2, let id = Int(opts.subArgs[1]) {
            try store.removeProject(id: id)
            print("Removed project #\(id)")
        }
        if opts.json {
            try emitJSON(store.state.projects)
        } else {
            for p in store.state.projects {
                print("#\(p.id)\t[\(p.priority.rawValue.uppercased())]\t\(p.name)")
            }
        }

    case "session":
        let action = opts.subArgs.first ?? "status"
        switch action {
        case "start":
            guard opts.subArgs.count >= 2, let id = Int(opts.subArgs[1]) else {
                throw LCCError.invalidData("Usage: life-cc session start <projectId>")
            }
            try store.startSession(projectId: id)
            print("Started AI session for project #\(id)")
        case "stop":
            if let rec = try store.stopSession() {
                print("Stopped session: \(rec.projectName) (\(rec.durationSeconds)s)")
            } else {
                print("No active session")
            }
        default:
            if let active = store.state.activeSession {
                let secs = Int(Date().timeIntervalSince(active.startedAt))
                print("Active session: #\(active.projectId) \(active.projectName) (\(secs)s elapsed)")
            } else {
                print("No active session")
            }
        }

    case "shoulder":
        let action = opts.subArgs.first ?? "status"
        switch action {
        case "minus":
            let days = try store.decrementShoulderDay()
            print("Shoulder recovery: \(days)d left (Muay Thai \(days > 0 ? "blocked" : "unlocked"))")
        case "heal":
            try store.healShoulder()
            print("Shoulder marked HEALED — Muay Thai unlocked")
        case "set":
            guard opts.subArgs.count >= 2, let days = Int(opts.subArgs[1]) else {
                throw LCCError.invalidData("Usage: life-cc shoulder set <days>")
            }
            try store.setShoulderDays(days)
            print("Shoulder recovery set to \(days)d")
        default:
            print("Shoulder recovery: \(store.state.settings.shoulderDaysLeft)d left")
        }

    case "week":
        let report = store.buildWeekSummary()
        if opts.json {
            struct WeekOut: Encodable {
                let habitCompletionPct: Int
                let totalSessionHours: Double
                let bestStreak: Int
                let kiteDays: Int
                let gymDays: Int
                let narrative: [String]
            }
            try emitJSON(WeekOut(
                habitCompletionPct: report.habitCompletionPct,
                totalSessionHours: report.totalSessionHours,
                bestStreak: report.bestStreak,
                kiteDays: report.kiteDays,
                gymDays: report.gymDays,
                narrative: report.narrative
            ))
        } else {
            print("7-Day Week Summary:")
            print("  Habit completion: \(report.habitCompletionPct)%")
            print("  AI session hours: \(report.totalSessionHours)h")
            print("  Best streak:      \(report.bestStreak)d")
            print("  Kite vs Gym:      \(report.kiteDays) kite / \(report.gymDays) gym day(s)")
            for line in report.narrative {
                print("  * \(line)")
            }
        }

    default:
        fputs("Unknown command: \(opts.command)\n", stderr)
        printUsage()
        exit(2)
    }
}

do {
    try await runCLI()
} catch {
    fputs("life-cc error: \(error.localizedDescription)\n", stderr)
    exit(1)
}
