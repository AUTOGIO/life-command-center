import AppIntents
import Foundation
import LifeCommandCenterCore

enum HabitChoice: String, AppEnum {
    case gym
    case kite
    case muay
    case dogs

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Habit"
    static let caseDisplayRepresentations: [HabitChoice: DisplayRepresentation] = [
        .gym: DisplayRepresentation(title: "Gym", synonyms: ["workout", "training"]),
        .kite: DisplayRepresentation(title: "Kitesurfing", synonyms: ["kite", "kitesurf"]),
        .muay: DisplayRepresentation(title: "Muay Thai", synonyms: ["boxing", "muay"]),
        .dogs: DisplayRepresentation(title: "Dog Training", synonyms: ["dogs", "dog"]),
    ]
}

struct GetKiteVerdictIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Kite & Daily Verdict"
    static let description = IntentDescription(
        "Fetches live Cabedelo wind, DNPVN tide, and today's GO KITE or GYM verdict."
    )

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let model = LCCAppModel.shared
        model.reloadDerivedState()
        await model.refreshWeather()
        let verdict = model.verdict
        let tideText = model.tideReading.map { " Tide \($0.formattedHeight) \($0.trend.label)." } ?? ""
        let text = "\(verdict.badgeText): \(verdict.reason).\(tideText)"
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

struct ToggleHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Habit"
    static let description = IntentDescription(
        "Marks a daily habit (Gym, Kitesurfing, Muay Thai, or Dog Training) done or open."
    )

    @Parameter(title: "Habit")
    var habit: HabitChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Toggle \(\.$habit)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let model = LCCAppModel.shared
        if let snap = model.habitSnapshots.first(where: { $0.habit.id == habit.rawValue }), snap.habit.blocked {
            let msg = "\(snap.habit.name) is locked (\(model.settings.shoulderDaysLeft) shoulder recovery day(s) left)."
            return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
        }
        model.toggleHabit(habit.rawValue)
        let isDone = model.habitSnapshots.first(where: { $0.habit.id == habit.rawValue })?.doneToday ?? false
        let msg = "\(habit.rawValue.capitalized) marked \(isDone ? "done" : "open")."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct ExportDailyToObsidianIntent: AppIntent {
    static let title: LocalizedStringResource = "Export Today to Obsidian"
    static let description = IntentDescription(
        "Appends or updates today's Life Command Center summary inside 31_work-vault/10-daily."
    )

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let model = LCCAppModel.shared
        model.reloadDerivedState()
        let msg = model.exportTodayToObsidian()
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct OpenCompanionAppIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Companion App"
    static let description = IntentDescription(
        "Opens an installed my-apps companion, launcher, or CLI tool by name."
    )

    @Parameter(title: "Name")
    var name: String

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$name)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let model = LCCAppModel.shared
        let msg = model.openCompanion(named: name)
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct LCCShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetKiteVerdictIntent(),
            phrases: [
                "Get kite verdict in \(.applicationName)",
                "Should I kite today in \(.applicationName)",
            ],
            shortTitle: "Kite Verdict",
            systemImageName: "wind"
        )
        AppShortcut(
            intent: ToggleHabitIntent(),
            phrases: [
                "Toggle \(\.$habit) in \(.applicationName)",
                "Log \(\.$habit) in \(.applicationName)",
            ],
            shortTitle: "Toggle Habit",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: ExportDailyToObsidianIntent(),
            phrases: [
                "Export today to Obsidian in \(.applicationName)",
                "Sync \(.applicationName) to Obsidian",
            ],
            shortTitle: "Export to Obsidian",
            systemImageName: "square.and.arrow.up"
        )
        AppShortcut(
            intent: OpenCompanionAppIntent(),
            phrases: [
                "Open \(\.$name) in \(.applicationName)",
                "Launch companion \(\.$name) in \(.applicationName)",
            ],
            shortTitle: "Open Companion",
            systemImageName: "square.grid.2x2"
        )
    }
}
