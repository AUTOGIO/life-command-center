import AppKit
import Foundation
import LifeCommandCenterCore
import Observation

enum LCCSidebarTab: String, CaseIterable, Identifiable {
    case today = "Today"
    case conditions = "Conditions & Tide"
    case week = "Week Review"
    case cockpit = "System Cockpit"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .today: return "sun.max"
        case .conditions: return "wind"
        case .week: return "chart.bar.xaxis"
        case .cockpit: return "square.grid.2x2"
        }
    }
}

@Observable
@MainActor
final class LCCAppModel {
    var selectedTab: LCCSidebarTab = .today
    var showingSettings: Bool = false
    var now: Date = Date()

    var currentWind: WindCurrent?
    var forecast48h: [WindHourlyPoint] = []
    var tideReading: TideReading?
    var nextExtremes: [TideEvent] = []
    var todayTideCurve: [TidePoint] = []
    var verdict: ConditionsVerdict = ConditionsAndNudgeEngine.evaluateConditions(
        settings: LCCSettings(),
        wind: nil,
        tide: nil
    )

    var habitSnapshots: [HabitStatusSnapshot] = []
    var heatmap28: [WeekDayCell] = []
    var weekSummary: WeekSummaryReport?
    var nudge: NudgeItem = NudgeItem(icon: "☀️", message: "Loading Life Command Center…", tags: [])
    var currentBlockIdx: Int = -1
    var calendarEvents: [CalendarEventItem] = []
    var calendarAccess: CalendarBridge.AccessState = .notDetermined
    var installedApps: [InstalledAppItem] = []

    var notesText: String = ""
    var selectedMood: String?
    var newProjectName: String = ""
    var newProjectPriority: ProjectPriority = .medium
    var weatherError: String?
    var isRefreshingWeather: Bool = false

    let store: StateStore
    private let tideEngine: TideEngine?
    private let weatherService = WeatherService()
    private let calendarBridge = CalendarBridge()
    private var timer: Timer?

    var settings: LCCSettings { store.state.settings }
    var projects: [AIProject] { store.state.projects }
    var activeSession: ActiveSession? { store.state.activeSession }

    init(store: StateStore = StateStore()) {
        self.store = store
        self.tideEngine = try? TideEngine.loadDefault()
        reloadDerivedState()
    }

    func start() {
        reloadDerivedState()
        refreshCalendar()
        installedApps = NativeAppsBridge.scanInstalled()
        Task { await refreshWeather() }

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.now = Date()
                self.updateTideOnly()
                self.currentBlockIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: self.now)
                self.nudge = ConditionsAndNudgeEngine.buildNudge(
                    at: self.now,
                    state: self.store.state,
                    verdict: self.verdict
                )
            }
        }
    }

    func reloadDerivedState() {
        let current = Date()
        now = current
        store.syncShoulderRecovery(at: current)
        notesText = store.notes(at: current)
        selectedMood = store.mood(at: current)
        habitSnapshots = store.habitSnapshots(at: current)
        heatmap28 = store.heatmap28(endingOn: current)
        weekSummary = store.buildWeekSummary(endingOn: current)
        currentBlockIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: current)
        updateTideOnly()
        nudge = ConditionsAndNudgeEngine.buildNudge(at: current, state: store.state, verdict: verdict)
    }

    func updateTideOnly() {
        guard let tideEngine else { return }
        let dateKey = StateStore.dateKey(for: now)
        tideReading = tideEngine.tide(at: now)
        nextExtremes = tideEngine.nextExtremes(after: now, count: 4)
        if todayTideCurve.isEmpty {
            todayTideCurve = tideEngine.dailyCurve(on: dateKey, stepMinutes: 30)
        }
        verdict = ConditionsAndNudgeEngine.evaluateConditions(
            settings: store.state.settings,
            wind: currentWind,
            tide: tideReading
        )
    }

    func refreshWeather() async {
        isRefreshingWeather = true
        defer { isRefreshingWeather = false }
        do {
            async let windTask = weatherService.fetchCurrentWind(
                lat: store.state.settings.lat,
                lon: store.state.settings.lon
            )
            async let forecastTask = weatherService.fetch48hWind(
                lat: store.state.settings.lat,
                lon: store.state.settings.lon
            )
            let (wind, forecast) = try await (windTask, forecastTask)
            self.currentWind = wind
            self.forecast48h = forecast
            self.weatherError = nil
            self.verdict = ConditionsAndNudgeEngine.evaluateConditions(
                settings: store.state.settings,
                wind: wind,
                tide: tideReading
            )
            self.nudge = ConditionsAndNudgeEngine.buildNudge(at: now, state: store.state, verdict: verdict)
        } catch {
            self.weatherError = error.localizedDescription
        }
    }

    func refreshCalendar() {
        calendarAccess = calendarBridge.accessState()
        if calendarAccess == .authorized {
            calendarEvents = calendarBridge.fetchTodayEvents(at: now)
        }
    }

    func requestCalendarAccess() {
        Task {
            let granted = await calendarBridge.requestAccess()
            calendarAccess = calendarBridge.accessState()
            if granted {
                calendarEvents = calendarBridge.fetchTodayEvents(at: now)
            }
        }
    }

    func toggleHabit(_ id: String) {
        _ = try? store.toggleHabit(id: id, at: now)
        reloadDerivedState()
    }

    func decrementShoulder() {
        _ = try? store.decrementShoulderDay(at: now)
        reloadDerivedState()
    }

    func healShoulder() {
        try? store.healShoulder(at: now)
        reloadDerivedState()
    }

    func toggleKiteStatus() {
        try? store.updateSettings({ settings in
            settings.kiteStatus = settings.kiteStatus == .ready ? .repair : .ready
        }, at: now)
        reloadDerivedState()
    }

    func saveSettings(_ draft: LCCSettings) {
        try? store.updateSettings({ settings in
            settings = draft
        }, at: now)
        showingSettings = false
        reloadDerivedState()
        Task { await refreshWeather() }
    }

    func addProject() {
        guard let _ = try? store.addProject(name: newProjectName, priority: newProjectPriority) else { return }
        newProjectName = ""
        reloadDerivedState()
    }

    func removeProject(_ id: Int) {
        try? store.removeProject(id: id)
        reloadDerivedState()
    }

    func toggleSession(for project: AIProject) {
        if store.state.activeSession?.projectId == project.id {
            _ = try? store.stopSession(at: now)
        } else {
            try? store.startSession(projectId: project.id, at: now)
        }
        reloadDerivedState()
    }

    func stopActiveSession() {
        _ = try? store.stopSession(at: now)
        reloadDerivedState()
    }

    func setMood(_ mood: String) {
        let next = selectedMood == mood ? nil : mood
        try? store.setMood(next, at: now)
        selectedMood = store.mood(at: now)
    }

    func saveNotes(_ text: String) {
        notesText = text
        try? store.setNotes(text, at: now)
    }

    func openApp(_ item: InstalledAppItem) {
        guard item.isInstalled else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: item.path))
    }

    func activeSessionElapsedString() -> String {
        guard let active = store.state.activeSession else { return "00:00" }
        let secs = max(0, Int(now.timeIntervalSince(active.startedAt)))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        return h > 0 ? String(format: "%02d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}
