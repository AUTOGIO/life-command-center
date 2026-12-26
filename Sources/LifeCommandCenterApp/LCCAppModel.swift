import AppKit
import EventKit
import Foundation
import LifeCommandCenterCore
import Observation

enum RemindersDisplayMode: String, CaseIterable, Identifiable {
    case byList = "By List"
    case byUrgency = "By Date"

    var id: String { rawValue }
}

enum LCCSidebarTab: String, CaseIterable, Identifiable {
    case command = "Command Center"
    case habits = "Habits"
    case today = "Today"
    case conditions = "Conditions & Tide"
    case week = "Week Review"
    case cockpit = "System Cockpit"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .command: return "square.grid.2x2"
        case .habits: return "checkmark.circle"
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
    static let shared = LCCAppModel()
    static let colorModeKey = "LCC.colorMode"
    static let fontScaleKey = "LCC.fontScaleStep"

    /// Geometric zoom factors used by the A- / A+ controls. Index `defaultFontScaleStep` (1.0) is actual size.
    static let fontScaleFactors: [CGFloat] = [0.8, 0.9, 1.0, 1.15, 1.3, 1.5, 1.7]
    static let defaultFontScaleStep = 2

    var selectedTab: LCCSidebarTab = .command
    var showingSettings: Bool = false
    var now: Date = Date()
    var colorMode: LCCColorMode
    var fontScaleStep: Int

    var currentWind: WindCurrent?
    var forecast48h: [WindHourlyPoint] = []
    var kiteWindows: [KiteWindow] = []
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
    var nudge: NudgeItem = NudgeItem(icon: "", message: "Loading Life Command Center…", tags: [])
    var currentBlockIdx: Int = -1

    var calendarEvents: [CalendarEventItem] = []
    var calendarAccess: CalendarBridge.AccessState = .notDetermined

    var remindersDisplayMode: RemindersDisplayMode = .byList
    var allIncompleteReminders: [ReminderItem] = []
    var reminderListDivisions: [ReminderListDivision] = []
    var showEmptySecondaryLists: Bool = false
    var expandedListIDs: Set<String> = []
    var reminderBands: [ReminderBand] = []
    var reminderAccess: RemindersBridge.AccessState = .notDetermined
    var reminderLists: [String] = []
    var newReminderTitle: String = ""
    var newReminderList: String = ""
    var newReminderDueToday: Bool = false
    var newListTitle: String = ""
    var revealedEmptyListIDs: Set<String> = []

    var pulseSummary: PulseSnapshotSummary?
    var installedApps: [InstalledAppItem] = []
    var runningCompanionNames: Set<String> = []
    var macHealthLastScan: Date?
    var baselineLastScan: Date?
    var myAppsInstallStamp: String?

    var notesText: String = ""
    var selectedMood: String?
    var newProjectName: String = ""
    var newProjectPriority: ProjectPriority = .medium
    var newHabitName: String = ""
    var weatherError: String?
    var statusBannerMessage: String?
    var isRefreshingWeather: Bool = false

    let store: StateStore
    private let tideEngine: TideEngine?
    private let weatherService = WeatherService()
    private let eventStore: EKEventStore
    private let calendarBridge: CalendarBridge
    private let remindersBridge: RemindersBridge

    private var lastCurveDateKey: String?
    private var knownReminderListIDs: Set<String> = []
    private var hasLoadedReminderLists = false
    private var slowTimer: Timer?
    private var sessionTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var started = false

    var settings: LCCSettings { store.state.settings }
    var scheduleBlocks: [ScheduleBlock] {
        ConditionsAndNudgeEngine.normalizedSchedule(store.state.scheduleBlocks)
    }
    var projects: [AIProject] { store.state.projects }
    var activeSession: ActiveSession? { store.state.activeSession }

    var openRemindersCount: Int {
        allIncompleteReminders.count
    }

    var overdueRemindersCount: Int {
        reminderBands.first(where: { $0.kind == .overdue })?.items.count ?? 0
    }

    /// Pinned "Focus" buckets (URGENT + TODAY), derived live from the loaded reminders and current time.
    var reminderFocus: ReminderFocusSummary {
        RemindersBridge.focusHighlights(allIncompleteReminders, at: now)
    }

    var urgentRemindersCount: Int {
        reminderFocus.urgentCount
    }

    var menuBarLabel: String {
        if let active = store.state.activeSession {
            return "SESSION \(activeSessionElapsedString()) · \(active.projectName)"
        }
        if let wind = currentWind {
            let tag = verdict.state == .go ? "KITE" : "GYM"
            let tideStr = tideReading.map { " · \($0.formattedHeight)" } ?? ""
            return "\(tag) \(Int(wind.speedKt.rounded()))kt\(tideStr)"
        }
        if let tideReading {
            return "TIDE \(tideReading.formattedHeight)"
        }
        return "LIFE_OS"
    }

    var palette: LCCPalette { LCCPalette(mode: colorMode) }

    init(store: StateStore = StateStore()) {
        self.store = store
        self.colorMode = LCCColorMode(rawValue: UserDefaults.standard.string(forKey: Self.colorModeKey) ?? "") ?? .standard
        if UserDefaults.standard.object(forKey: Self.fontScaleKey) != nil {
            let saved = UserDefaults.standard.integer(forKey: Self.fontScaleKey)
            self.fontScaleStep = min(max(saved, 0), Self.fontScaleFactors.count - 1)
        } else {
            self.fontScaleStep = Self.defaultFontScaleStep
        }
        self.tideEngine = try? TideEngine.loadDefault()
        let sharedStore = EKEventStore()
        self.eventStore = sharedStore
        self.calendarBridge = CalendarBridge(store: sharedStore)
        self.remindersBridge = RemindersBridge(store: sharedStore)
        reloadDerivedState()
    }

    func start() {
        guard !started else { return }
        started = true

        reloadDerivedState()
        refreshCalendar()
        refreshPulse()
        refreshCockpit()
        Task {
            await refreshReminders()
            await refreshWeather()
        }

        observers = [
            NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshCalendar()
                    await self?.refreshReminders()
                }
            },
            NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshCalendar()
                    self?.refreshPulse()
                    self?.refreshCockpit()
                    await self?.refreshReminders()
                }
            }
        ]

        slowTimer?.invalidate()
        slowTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.now = Date()
                self.updateTideOnly()
                self.currentBlockIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: self.now, blocks: self.scheduleBlocks)
                self.refreshPulse()
                self.refreshCockpit()
                self.updateNudge()
            }
        }
        syncSessionTimer()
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
        currentBlockIdx = ConditionsAndNudgeEngine.currentBlockIndex(at: current, blocks: scheduleBlocks)
        updateTideOnly()
        updateKiteWindows()
        updateNudge()
        syncSessionTimer()
    }

    private func syncSessionTimer() {
        if store.state.activeSession != nil {
            if sessionTimer == nil {
                sessionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        self?.now = Date()
                    }
                }
            }
        } else {
            sessionTimer?.invalidate()
            sessionTimer = nil
        }
    }

    private func updateNudge() {
        nudge = ConditionsAndNudgeEngine.buildNudge(
            at: now,
            state: store.state,
            verdict: verdict,
            pulse: pulseSummary,
            overdueReminderCount: overdueRemindersCount
        )
    }

    func updateTideOnly() {
        guard let tideEngine else { return }
        let dateKey = StateStore.dateKey(for: now)
        tideReading = tideEngine.tide(at: now)
        nextExtremes = tideEngine.nextExtremes(after: now, count: 4)
        if lastCurveDateKey != dateKey || todayTideCurve.isEmpty {
            todayTideCurve = tideEngine.dailyCurve(on: dateKey, stepMinutes: 30)
            lastCurveDateKey = dateKey
        }
        verdict = ConditionsAndNudgeEngine.evaluateConditions(
            settings: store.state.settings,
            wind: currentWind,
            tide: tideReading
        )
    }

    private func updateKiteWindows() {
        kiteWindows = ConditionsAndNudgeEngine.findKiteWindows(
            settings: store.state.settings,
            forecast: forecast48h,
            tideEngine: tideEngine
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
            self.updateKiteWindows()
            self.updateNudge()
            NotificationManager.shared.notifyKiteGoIfNeeded(
                verdict: verdict,
                wind: wind,
                tide: tideReading,
                enabled: store.state.settings.enableKiteNotifications
            )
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

    func refreshReminders() async {
        reminderAccess = remindersBridge.accessState()
        if reminderAccess == .authorized {
            let allItems = await remindersBridge.fetchAllIncompleteReminders()
            allIncompleteReminders = allItems
            reminderLists = remindersBridge.availableListNames()
            syncRevealedEmptyLists()
            recomputeReminderDivisions()

            let windowed = RemindersBridge.filterForUrgencyWindow(allItems, dayRange: 5, at: now)
            reminderBands = RemindersBridge.groupByUrgency(windowed, at: now)

            let selectedKey = RemindersBridge.normalizeListName(newReminderList)
            let selectedStillExists = reminderLists.contains {
                RemindersBridge.normalizeListName($0) == selectedKey
            }
            if newReminderList.isEmpty || !selectedStillExists {
                newReminderList = reminderLists.first(where: {
                    RemindersBridge.normalizeListName($0) == "to do"
                }) ?? reminderLists.first ?? ""
            }
        } else {
            allIncompleteReminders = []
            reminderListDivisions = []
            reminderBands = []
            reminderLists = []
            revealedEmptyListIDs = []
            knownReminderListIDs = []
            hasLoadedReminderLists = false
        }
        updateNudge()
    }

    func recomputeReminderDivisions() {
        reminderListDivisions = RemindersBridge.groupByList(
            allIncompleteReminders,
            availableListNames: reminderLists,
            includeEmptySecondaryLists: showEmptySecondaryLists,
            revealedEmptyListIDs: revealedEmptyListIDs
        )
    }

    private func syncRevealedEmptyLists() {
        let currentIDs = Set(reminderLists.map { RemindersBridge.normalizeListName($0) })
        if hasLoadedReminderLists {
            revealedEmptyListIDs.formUnion(currentIDs.subtracting(knownReminderListIDs))
        }
        knownReminderListIDs = currentIDs
        hasLoadedReminderLists = true

        let occupiedIDs = Set(
            allIncompleteReminders
                .filter { !$0.isCompleted }
                .map { RemindersBridge.normalizeListName($0.listName) }
        )
        revealedEmptyListIDs = revealedEmptyListIDs.intersection(currentIDs).subtracting(occupiedIDs)
    }

    func setShowEmptySecondaryLists(_ show: Bool) {
        showEmptySecondaryLists = show
        recomputeReminderDivisions()
    }

    func toggleExpandList(_ id: String) {
        if expandedListIDs.contains(id) {
            expandedListIDs.remove(id)
        } else {
            expandedListIDs.insert(id)
        }
    }

    func selectQuickAddList(_ listName: String) {
        newReminderList = listName
    }

    func requestRemindersAccess() {
        Task {
            _ = await remindersBridge.requestAccess()
            await refreshReminders()
        }
    }

    func completeReminder(_ item: ReminderItem) {
        do {
            try remindersBridge.completeReminder(identifier: item.id)
            Task { await refreshReminders() }
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func createReminderList() {
        guard reminderAccess == .authorized else {
            requestRemindersAccess()
            return
        }
        do {
            let created = try remindersBridge.createList(named: newListTitle)
            newListTitle = ""
            revealedEmptyListIDs.insert(RemindersBridge.normalizeListName(created))
            newReminderList = created
            statusBannerMessage = "Created list '\(created)'."
            Task { await refreshReminders() }
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func deleteReminderList(_ listName: String) {
        guard reminderAccess == .authorized else {
            requestRemindersAccess()
            return
        }
        Task {
            do {
                let deleted = try await remindersBridge.deleteEmptyList(named: listName)
                if deleted {
                    revealedEmptyListIDs.remove(RemindersBridge.normalizeListName(listName))
                    statusBannerMessage = "Deleted empty list '\(listName)'."
                } else {
                    statusBannerMessage = "List '\(listName)' not found."
                }
                await refreshReminders()
            } catch {
                statusBannerMessage = error.localizedDescription
            }
        }
    }

    func addQuickReminder() {
        let title = newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            _ = try remindersBridge.createReminder(
                title: title,
                listName: newReminderList.isEmpty ? nil : newReminderList,
                dueDate: newReminderDueToday ? now : nil,
                includeTime: false
            )
            newReminderTitle = ""
            Task { await refreshReminders() }
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func addShoulderClearReminder() {
        guard reminderAccess == .authorized else {
            requestRemindersAccess()
            return
        }
        let targetDate: Date
        if let targetKey = store.state.settings.shoulderTargetDate,
           let parsed = StateStore.parseDateKey(targetKey) {
            targetDate = parsed
        } else {
            targetDate = StateStore.addDays(max(1, store.state.settings.shoulderDaysLeft), to: now)
        }
        do {
            _ = try remindersBridge.createReminder(
                title: "Shoulder recovery check — Muay Thai unlock",
                listName: reminderLists.first(where: { $0.caseInsensitiveCompare("General") == .orderedSame }) ?? reminderLists.first,
                dueDate: targetDate,
                includeTime: false,
                notes: "Scheduled from Life Command Center"
            )
            statusBannerMessage = "Added shoulder-clear reminder."
            Task { await refreshReminders() }
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func scheduleKiteWindowInReminders(_ window: KiteWindow) {
        guard reminderAccess == .authorized else {
            requestRemindersAccess()
            return
        }
        do {
            _ = try remindersBridge.createReminder(
                title: "Kite Window (\(Int(window.minWindKt.rounded()))–\(Int(window.maxWindKt.rounded())) kt \(window.directionLabel))",
                listName: reminderLists.first(where: { $0.caseInsensitiveCompare("General") == .orderedSame }) ?? reminderLists.first,
                dueDate: window.start,
                includeTime: true,
                notes: "Gusts max \(window.maxGustKt) kt · Tide \(String(format: "%.2f", window.minTideM))–\(String(format: "%.2f", window.maxTideM))m"
            )
            statusBannerMessage = "Scheduled kite window in Reminders."
            Task { await refreshReminders() }
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func scheduleKiteWindowInCalendar(_ window: KiteWindow) {
        guard calendarAccess == .authorized else {
            requestCalendarAccess()
            return
        }
        do {
            try calendarBridge.createEvent(
                title: "Kite Session (\(Int(window.minWindKt.rounded()))–\(Int(window.maxWindKt.rounded())) kt \(window.directionLabel))",
                startDate: window.start,
                endDate: window.end,
                notes: "Gusts <= \(window.maxGustKt) kt · Tide \(String(format: "%.2f", window.minTideM))–\(String(format: "%.2f", window.maxTideM))m"
            )
            statusBannerMessage = "Added kite window to macOS Calendar."
            refreshCalendar()
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    func refreshPulse() {
        pulseSummary = PulseBridge.load(now: now)
        updateNudge()
    }

    func startSessionForPulseRepo(_ repo: PulseRepoItem) {
        _ = try? store.startOrLinkPulseRepoSession(repoName: repo.name, priority: .high, at: now)
        reloadDerivedState()
    }

    func openDailyPulse() {
        if let item = installedApps.first(where: { $0.name == "Daily Pulse" && $0.isInstalled }) {
            openApp(item)
        } else {
            let fallback = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/my-apps/Daily Pulse.app")
            if FileManager.default.fileExists(atPath: fallback.path) {
                NSWorkspace.shared.open(fallback)
            }
        }
    }

    @discardableResult
    func exportTodayToObsidian() -> String {
        do {
            let result = try ObsidianDailyExporter.exportDay(
                state: store.state,
                verdict: verdict,
                wind: currentWind,
                tide: tideReading,
                date: now
            )
            let msg = "Synced to 31_work-vault/10-daily/\(result.url.lastPathComponent)"
            statusBannerMessage = msg
            return msg
        } catch {
            let msg = "Obsidian export failed: \(error.localizedDescription)"
            statusBannerMessage = msg
            return msg
        }
    }

    func toggleHabit(_ id: String) {
        _ = try? store.toggleHabit(id: id, at: now)
        reloadDerivedState()
    }

    func addHabit() {
        guard (try? store.addHabit(name: newHabitName)) != nil else { return }
        newHabitName = ""
        reloadDerivedState()
    }

    func removeHabit(_ id: String) {
        try? store.removeHabit(id: id)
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

    func saveScheduleBlocks(_ blocks: [ScheduleBlock]) {
        try? store.replaceScheduleBlocks(blocks)
        reloadDerivedState()
    }

    func saveSettings(_ draft: LCCSettings) {
        let shouldPromptNotifications = draft.enableKiteNotifications && !store.state.settings.enableKiteNotifications
        try? store.updateSettings({ settings in
            settings = draft
        }, at: now)
        showingSettings = false
        reloadDerivedState()
        if shouldPromptNotifications {
            Task { _ = await NotificationManager.shared.requestAuthorization() }
        }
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

    func toggleBloombergPalette() {
        colorMode = colorMode == .bloomberg ? .standard : .bloomberg
        UserDefaults.standard.set(colorMode.rawValue, forKey: Self.colorModeKey)
    }

    /// Global zoom factor applied to the whole app content, driven by the toolbar A- / A+ buttons.
    var fontScale: CGFloat {
        Self.fontScaleFactors[min(max(fontScaleStep, 0), Self.fontScaleFactors.count - 1)]
    }

    var canIncreaseFontScale: Bool { fontScaleStep < Self.fontScaleFactors.count - 1 }
    var canDecreaseFontScale: Bool { fontScaleStep > 0 }
    var isDefaultFontScale: Bool { fontScaleStep == Self.defaultFontScaleStep }

    func increaseFontScale() { setFontScaleStep(fontScaleStep + 1) }
    func decreaseFontScale() { setFontScaleStep(fontScaleStep - 1) }
    func resetFontScale() { setFontScaleStep(Self.defaultFontScaleStep) }

    private func setFontScaleStep(_ step: Int) {
        let clamped = min(max(step, 0), Self.fontScaleFactors.count - 1)
        guard clamped != fontScaleStep else { return }
        fontScaleStep = clamped
        UserDefaults.standard.set(clamped, forKey: Self.fontScaleKey)
    }

    func setMood(_ mood: String) {
        let canonical = LCCMood.canonical(mood) ?? mood
        let current = LCCMood.canonical(selectedMood)
        let next = current == canonical ? nil : canonical
        try? store.setMood(next, at: now)
        selectedMood = store.mood(at: now)
    }

    func saveNotes(_ text: String) {
        notesText = text
        try? store.setNotes(text, at: now)
    }

    func refreshCockpit() {
        installedApps = NativeAppsBridge.scanCatalog()
        runningCompanionNames = Set(
            NSWorkspace.shared.runningApplications.compactMap { app in
                app.localizedName.map(NativeAppsBridge.normalize)
            }
        )
        macHealthLastScan = NativeAppsBridge.latestReportDate(in: NativeAppsBridge.defaultMacHealthReportsURL())
        baselineLastScan = NativeAppsBridge.latestReportDate(in: NativeAppsBridge.defaultBaselineReportsURL())
        myAppsInstallStamp = NativeAppsBridge.lastInstallStamp()
    }

    var cockpitPinnedItems: [InstalledAppItem] {
        store.state.cockpitPinnedIDs.compactMap { id in installedApps.first(where: { $0.id == id }) }
    }

    var cockpitRecentItems: [InstalledAppItem] {
        store.state.cockpitRecentIDs.compactMap { id in installedApps.first(where: { $0.id == id }) }
    }

    func isCompanionRunning(_ item: InstalledAppItem) -> Bool {
        runningCompanionNames.contains(NativeAppsBridge.normalize(item.name))
    }

    func lastScanDate(for item: InstalledAppItem) -> Date? {
        let key = NativeAppsBridge.normalize(item.name)
        if key.contains("machealth") { return macHealthLastScan }
        if key.contains("macbookairbaseline") { return baselineLastScan }
        return nil
    }

    func toggleCockpitPin(_ item: InstalledAppItem) {
        try? store.toggleCockpitPin(id: item.id)
    }

    func isCockpitPinned(_ item: InstalledAppItem) -> Bool {
        store.state.cockpitPinnedIDs.contains(item.id)
    }

    func revealCompanion(_ item: InstalledAppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
    }

    func copyCompanionPath(_ item: InstalledAppItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.path, forType: .string)
        statusBannerMessage = "Copied path for \(item.name)."
    }

    func openApp(_ item: InstalledAppItem) {
        guard item.isInstalled else { return }
        switch item.kind {
        case .app, .launcher:
            NSWorkspace.shared.open(URL(fileURLWithPath: item.path))
        case .tool:
            try? NativeAppsBridge.launch(item)
        }
        try? store.recordCockpitOpen(id: item.id)
        refreshCockpit()
    }

    @discardableResult
    func openCompanion(named name: String) -> String {
        refreshCockpit()
        guard let item = NativeAppsBridge.resolve(name: name, in: installedApps) else {
            let msg = "No companion named \(name)."
            statusBannerMessage = msg
            return msg
        }
        guard item.isInstalled else {
            let msg = "\(item.name) is not installed."
            statusBannerMessage = msg
            return msg
        }
        openApp(item)
        let msg = "Opened \(item.name)."
        statusBannerMessage = msg
        return msg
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
