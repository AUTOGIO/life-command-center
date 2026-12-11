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
          status                                  Today block, nudge, kite verdict, habits & tide
          kite                                    Live wind + DNPVN tide + GO KITE / GYM verdict
          tide [--date YYYY-MM-DD]                DNPVN tide level, trend, and next extremes
          habits [toggle <id>]                    List habits & streaks or toggle gym|kite|muay|dogs
          projects [add <name> | remove <id>]     List, add, or remove AI projects
          session [start <id> | stop | status]    Track deep-work AI session timer
          shoulder [minus | heal | set <days>]    Manage shoulder recovery countdown
          week                                    Real 7-day habit, session, and kite/gym summary
          help                                    Show this help text

        OPTIONS:
          --state-path <path>   Override state.json location
          --offline             Skip Open-Meteo network fetch (use DNPVN tide only)
          --priority <level>    Project priority for `projects add` (high|medium|low)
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
        let verdict = ConditionsAndNudgeEngine.evaluateConditions(settings: store.state.settings, wind: wind, tide: tide)
        let blockIdx = ConditionsAndNudgeEngine.currentBlockIndex()
        let block = blockIdx >= 0 ? ConditionsAndNudgeEngine.scheduleBlocks[blockIdx] : nil
        let nudge = ConditionsAndNudgeEngine.buildNudge(state: store.state, verdict: verdict)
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
                let windKt: Double?
                let habitsDoneToday: [String]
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
                windKt: wind?.speedKt,
                habitsDoneToday: habits.filter(\.doneToday).map { $0.habit.id }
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
                print("Tide:     \(tide.formattedHeight) (\(tide.trend.label) \(tide.trend.arrow))")
            }
            if let wind {
                print("Wind:     \(wind.speedKt) kt \(wind.directionLabel) (gusts \(wind.gustsKt) kt, \(Int(wind.temperatureC))°C)")
            }
            print("Habits:")
            for snap in habits {
                let mark = snap.habit.blocked ? "BLOCKED" : (snap.doneToday ? "DONE" : "OPEN")
                print("  - [\(mark)] \(snap.habit.emoji) \(snap.habit.name) (streak: \(snap.streakDays)d)")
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
                let tideHeightM: Double?
                let tideTrend: String?
            }
            try emitJSON(KitePayload(
                headline: verdict.headline,
                badge: verdict.badgeText,
                reason: verdict.reason,
                windKt: wind?.speedKt,
                gustsKt: wind?.gustsKt,
                direction: wind?.directionLabel,
                tideHeightM: tide.map { ($0.height * 100).rounded() / 100 },
                tideTrend: tide?.trend.rawValue
            ))
        } else {
            print("\(verdict.headline) · [\(verdict.badgeText)]")
            print("Reason: \(verdict.reason)")
            if let wind {
                print("Wind:   \(wind.speedKt) kt \(wind.directionLabel) (gusts \(wind.gustsKt) kt)")
            } else {
                print("Wind:   offline / unavailable")
            }
            if let tide {
                print("Tide:   \(tide.formattedHeight) \(tide.trend.label) \(tide.trend.arrow)")
            }
        }

    case "tide":
        let engine = try TideEngine.loadDefault()
        let targetDate = opts.dateKey ?? StateStore.dateKey()
        let current = engine.tide()
        let next4 = engine.nextExtremes(count: 4)
        let dayEvents = engine.events(on: targetDate)

        if opts.json {
            struct TideOut: Encodable {
                let currentHeightM: Double?
                let currentTrend: String?
                let dateKey: String
                let dayEvents: [TideEvent]
                let nextExtremes: [TideEvent]
            }
            try emitJSON(TideOut(
                currentHeightM: current.map { ($0.height * 100).rounded() / 100 },
                currentTrend: current?.trend.rawValue,
                dateKey: targetDate,
                dayEvents: dayEvents,
                nextExtremes: next4
            ))
        } else {
            if let current {
                print("Porto de Cabedelo (DNPVN 2026): \(current.formattedHeight) \(current.trend.label) \(current.trend.arrow)")
            }
            print("Events on \(targetDate):")
            for ev in dayEvents {
                print("  - \(ev.iso.suffix(5))  \(ev.type == "H" ? "High" : "Low ")  \(String(format: "%.2f", ev.height))m")
            }
            print("Next extremes:")
            for ev in next4 {
                print("  -> \(ev.iso)  \(ev.type == "H" ? "High" : "Low ")  \(String(format: "%.2f", ev.height))m")
            }
        }

    case "habits":
        if opts.subArgs.first == "toggle", opts.subArgs.count >= 2 {
            let id = opts.subArgs[1]
            let done = try store.toggleHabit(id: id)
            print("Habit '\(id)' -> \(done ? "DONE" : "OPEN")")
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
                print("\(snap.habit.id)\t[\(flag)]\t\(snap.habit.emoji) \(snap.habit.name)\tstreak=\(snap.streakDays)d")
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
