import EventKit
import Foundation

/// EventKit bridge for Apple Reminders: read Overdue/Today/Upcoming plus interactive complete, quick-add, and list create/delete.
public final class RemindersBridge: @unchecked Sendable {
    public enum AccessState: String, Sendable {
        case authorized
        case notDetermined
        case denied
    }

    public let store: EKEventStore

    public init(store: EKEventStore = EKEventStore()) {
        self.store = store
    }

    public func accessState() -> AccessState {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        switch status {
        case .fullAccess, .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted, .writeOnly:
            return .denied
        @unknown default:
            return .denied
        }
    }

    public func requestAccess() async -> Bool {
        do {
            return try await store.requestFullAccessToReminders()
        } catch {
            return false
        }
    }

    public func availableListNames() -> [String] {
        guard accessState() == .authorized else { return [] }
        store.reset()
        return store.calendars(for: .reminder)
            .map(\.title)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public func fetchOpenReminders(
        dayRange: Int = 5,
        includeHighPriorityUndated: Bool = true,
        at now: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) async -> [ReminderItem] {
        let all = await fetchAllIncompleteReminders(timeZone: timeZone)
        return Self.filterForUrgencyWindow(
            all,
            dayRange: dayRange,
            includeHighPriorityUndated: includeHighPriorityUndated,
            at: now,
            timeZone: timeZone
        )
    }

    public func fetchAllIncompleteReminders(
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) async -> [ReminderItem] {
        guard accessState() == .authorized else { return [] }
        store.reset()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone

        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let snapshotStore = store

        return await withCheckedContinuation { continuation in
            snapshotStore.fetchReminders(matching: predicate) { ekReminders in
                let mapped: [ReminderItem] = (ekReminders ?? []).map { r in
                    let due = Self.dueDate(for: r, calendar: cal)
                    let title = (r.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    return ReminderItem(
                        id: r.calendarItemIdentifier,
                        title: title.isEmpty ? "Untitled reminder" : title,
                        dueDate: due,
                        hasTime: r.dueDateComponents?.hour != nil,
                        listName: r.calendar?.title ?? "Reminders",
                        priority: r.priority,
                        notes: r.notes,
                        isCompleted: r.isCompleted
                    )
                }
                continuation.resume(returning: Self.sortItems(mapped))
            }
        }
    }

    public static func filterForUrgencyWindow(
        _ items: [ReminderItem],
        dayRange: Int = 5,
        includeHighPriorityUndated: Bool = true,
        at now: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> [ReminderItem] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let startOfToday = cal.startOfDay(for: now)
        let endOfWindow = cal.date(byAdding: .day, value: max(1, dayRange) + 1, to: startOfToday) ?? now

        let filtered = items.filter { item in
            if let due = item.dueDate {
                return due < endOfWindow
            }
            return includeHighPriorityUndated && item.priority > 0
        }
        return sortItems(filtered)
    }

    private static func sortItems(_ items: [ReminderItem]) -> [ReminderItem] {
        items.sorted { lhs, rhs in
            switch (lhs.dueDate, rhs.dueDate) {
            case let (l?, r?):
                if l != r { return l < r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    public static func validatedNewListName(_ name: String, existingNames: [String]) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LCCError.invalidData("List name cannot be empty")
        }
        let key = normalizeListName(trimmed)
        if existingNames.contains(where: { normalizeListName($0) == key }) {
            throw LCCError.invalidData("A list named '\(trimmed)' already exists")
        }
        return trimmed
    }

    @discardableResult
    public func createList(named listName: String) throws -> String {
        guard accessState() == .authorized else {
            throw LCCError.invalidData("Reminders access is not authorized")
        }
        store.reset()
        let existing = store.calendars(for: .reminder).map(\.title)
        let trimmed = try Self.validatedNewListName(listName, existingNames: existing)
        guard let source = reminderListSource() else {
            throw LCCError.invalidData("No Reminders account is available to create a list")
        }

        let calendar = EKCalendar(for: .reminder, eventStore: store)
        calendar.title = trimmed
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        return calendar.title
    }

    @discardableResult
    public func deleteEmptyList(named listName: String) async throws -> Bool {
        guard accessState() == .authorized else {
            throw LCCError.invalidData("Reminders access is not authorized")
        }
        store.reset()
        let targetKey = Self.normalizeListName(listName)
        guard let calendar = store.calendars(for: .reminder).first(where: {
            Self.normalizeListName($0.title) == targetKey
        }) else {
            return false
        }

        let predicate = store.predicateForReminders(in: [calendar])
        let snapshotStore = store
        let count: Int = await withCheckedContinuation { continuation in
            snapshotStore.fetchReminders(matching: predicate) { items in
                continuation.resume(returning: (items ?? []).count)
            }
        }
        guard count == 0 else {
            throw LCCError.invalidData("Refusing to delete '\(calendar.title)': it still has \(count) reminder(s)")
        }
        try store.removeCalendar(calendar, commit: true)
        return true
    }

    public static let primaryListOrder = ["To Do", "Appointments", "Computer", "Supermarket", "Home"]

    public static func normalizeListName(_ name: String) -> String {
        name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    public static func listMetadata(for name: String) -> (systemImage: String, tintName: String) {
        switch normalizeListName(name) {
        case "to do":
            return ("checklist", "blue")
        case "appointments":
            return ("calendar.badge.clock", "yellow")
        case "computer":
            return ("laptopcomputer", "indigo")
        case "supermarket":
            return ("cart", "orange")
        case "home":
            return ("house", "teal")
        case "inbox":
            return ("tray", "blue")
        case "personal":
            return ("person", "blue")
        case "someday":
            return ("clock", "blue")
        case "barbecue":
            return ("flame", "orange")
        case "groceries":
            return ("carrot", "green")
        default:
            return ("list.bullet", "secondary")
        }
    }

    /// Groups incomplete reminders into primary list divisions (`To Do`, `Appointments`, `Computer`, `Supermarket`, `Home`)
    /// plus any other lists that have open items (or all lists if `includeEmptySecondaryLists` is true).
    /// Primary cards appear only when that list still exists or still has open items.
    public static func groupByList(
        _ items: [ReminderItem],
        availableListNames: [String] = [],
        includeEmptySecondaryLists: Bool = false,
        revealedEmptyListIDs: Set<String> = []
    ) -> [ReminderListDivision] {
        let active = items.filter { !$0.isCompleted }
        var grouped: [String: [ReminderItem]] = [:]
        var displayTitleByKey: [String: String] = [:]

        for name in availableListNames {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = normalizeListName(trimmed)
            if displayTitleByKey[key] == nil {
                displayTitleByKey[key] = trimmed
            }
        }

        for item in active {
            let trimmed = item.listName.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = trimmed.isEmpty ? "Reminders" : trimmed
            let key = normalizeListName(title)
            if displayTitleByKey[key] == nil {
                displayTitleByKey[key] = title
            }
            grouped[key, default: []].append(item)
        }

        var divisions: [ReminderListDivision] = []
        var consumedKeys = Set<String>()

        for primaryTitle in primaryListOrder {
            let key = normalizeListName(primaryTitle)
            consumedKeys.insert(key)
            let listItems = sortItems(grouped[key] ?? [])
            guard displayTitleByKey[key] != nil || !listItems.isEmpty else { continue }
            let resolvedTitle = displayTitleByKey[key] ?? primaryTitle
            let meta = listMetadata(for: resolvedTitle)
            divisions.append(
                ReminderListDivision(
                    id: key,
                    title: resolvedTitle,
                    systemImage: meta.systemImage,
                    tintName: meta.tintName,
                    items: listItems,
                    isPrimary: true
                )
            )
        }

        let secondaryKeys = Set(displayTitleByKey.keys).subtracting(consumedKeys).sorted { lhs, rhs in
            let lTitle = displayTitleByKey[lhs] ?? lhs
            let rTitle = displayTitleByKey[rhs] ?? rhs
            return lTitle.localizedStandardCompare(rTitle) == .orderedAscending
        }

        for key in secondaryKeys {
            let listItems = sortItems(grouped[key] ?? [])
            if listItems.isEmpty && !includeEmptySecondaryLists && !revealedEmptyListIDs.contains(key) {
                continue
            }
            let title = displayTitleByKey[key] ?? key
            let meta = listMetadata(for: title)
            divisions.append(
                ReminderListDivision(
                    id: key,
                    title: title,
                    systemImage: meta.systemImage,
                    tintName: meta.tintName,
                    items: listItems,
                    isPrimary: false
                )
            )
        }

        return divisions
    }

    public func completeReminder(identifier: String) throws {
        guard accessState() == .authorized else {
            throw LCCError.invalidData("Reminders access is not authorized")
        }
        guard let item = store.calendarItem(withIdentifier: identifier) as? EKReminder else {
            throw LCCError.invalidData("Reminder not found")
        }
        item.isCompleted = true
        item.completionDate = Date()
        try store.save(item, commit: true)
    }

    @discardableResult
    public func createReminder(
        title: String,
        listName: String? = nil,
        dueDate: Date? = nil,
        includeTime: Bool = true,
        notes: String? = nil,
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) throws -> ReminderItem {
        guard accessState() == .authorized else {
            throw LCCError.invalidData("Reminders access is not authorized")
        }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LCCError.invalidData("Reminder title cannot be empty")
        }

        let reminder = EKReminder(eventStore: store)
        reminder.title = trimmed
        reminder.notes = notes

        if let listName, !listName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let matched = store.calendars(for: .reminder).first(where: {
               $0.title.compare(listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
           }) {
            reminder.calendar = matched
        } else {
            reminder.calendar = store.defaultCalendarForNewReminders()
        }

        if let dueDate {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            let comps: Set<Calendar.Component> = includeTime
                ? [.year, .month, .day, .hour, .minute]
                : [.year, .month, .day]
            var dc = cal.dateComponents(comps, from: dueDate)
            dc.timeZone = timeZone
            reminder.dueDateComponents = dc
        }

        try store.save(reminder, commit: true)
        return ReminderItem(
            id: reminder.calendarItemIdentifier,
            title: trimmed,
            dueDate: dueDate,
            hasTime: dueDate != nil && includeTime,
            listName: reminder.calendar?.title ?? "Reminders",
            priority: reminder.priority,
            notes: notes,
            isCompleted: false
        )
    }

    /// Pure Foundation "Focus" highlighting for the Today view.
    /// URGENT = high priority (Apple 1...4) OR overdue. TODAY = due today, excluding anything already URGENT.
    /// Completed items are ignored and each bucket is sorted with the shared ordering.
    public static func focusHighlights(
        _ items: [ReminderItem],
        at now: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> ReminderFocusSummary {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let todayStart = cal.startOfDay(for: now)
        let tomorrowStart = cal.date(byAdding: .day, value: 1, to: todayStart) ?? now

        let active = items.filter { !$0.isCompleted }

        let urgent = sortItems(active.filter { item in
            item.isHighPriority || item.isOverdue(at: now, timeZone: timeZone)
        })

        let urgentIDs = Set(urgent.map(\.id))
        let today = sortItems(active.filter { item in
            guard !urgentIDs.contains(item.id) else { return false }
            guard let due = item.dueDate else { return false }
            return due >= todayStart && due < tomorrowStart
        })

        return ReminderFocusSummary(urgent: urgent, today: today)
    }

    /// Pure Foundation urgency grouping (Overdue / Today / Upcoming). Empty bands are omitted.
    public static func groupByUrgency(
        _ items: [ReminderItem],
        at now: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> [ReminderBand] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let todayStart = cal.startOfDay(for: now)
        let tomorrowStart = cal.date(byAdding: .day, value: 1, to: todayStart) ?? now

        let active = items.filter { !$0.isCompleted }
        let sorted = active.sorted { lhs, rhs in
            switch (lhs.dueDate, rhs.dueDate) {
            case let (l?, r?):
                if l != r { return l < r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }

        let overdue = sorted.filter { item in
            guard let due = item.dueDate else { return false }
            return due < todayStart
        }
        let today = sorted.filter { item in
            guard let due = item.dueDate else { return true } // high-priority undated surfaces in Today
            return due >= todayStart && due < tomorrowStart
        }
        let upcoming = sorted.filter { item in
            guard let due = item.dueDate else { return false }
            return due >= tomorrowStart
        }

        var bands: [ReminderBand] = []
        if !overdue.isEmpty { bands.append(ReminderBand(kind: .overdue, items: overdue)) }
        if !today.isEmpty { bands.append(ReminderBand(kind: .today, items: today)) }
        if !upcoming.isEmpty { bands.append(ReminderBand(kind: .upcoming, items: upcoming)) }
        return bands
    }

    private static func dueDate(for reminder: EKReminder, calendar: Calendar) -> Date? {
        guard var comps = reminder.dueDateComponents else { return nil }
        if comps.calendar == nil { comps.calendar = calendar }
        return comps.date ?? calendar.date(from: comps)
    }

    private func reminderListSource() -> EKSource? {
        if let source = store.defaultCalendarForNewReminders()?.source {
            return source
        }
        if let source = store.sources.first(where: { !$0.calendars(for: .reminder).isEmpty }) {
            return source
        }
        return store.sources.first
    }
}
