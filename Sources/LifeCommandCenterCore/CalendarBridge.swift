import EventKit
import Foundation

/// Read-only EventKit bridge for today's macOS Calendar events (iCloud + configured Google accounts).
public final class CalendarBridge: @unchecked Sendable {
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
        let status = EKEventStore.authorizationStatus(for: .event)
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
            return try await store.requestFullAccessToEvents()
        } catch {
            return false
        }
    }

    public func fetchTodayEvents(at now: Date = Date(), timeZone: TimeZone = TideEngine.fortalezaTimeZone) -> [CalendarEventItem] {
        guard accessState() == .authorized else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let startOfDay = cal.startOfDay(for: now)
        guard let endOfDay = cal.date(byAdding: .day, value: 1, to: startOfDay) else { return [] }

        let predicate = store.predicateForEvents(withStart: startOfDay, end: endOfDay, calendars: nil)
        let ekEvents = store.events(matching: predicate)
        return ekEvents
            .sorted { $0.startDate < $1.startDate }
            .map { ev in
                CalendarEventItem(
                    id: ev.eventIdentifier ?? "\(ev.title ?? "event")-\(ev.startDate.timeIntervalSince1970)",
                    title: ev.title ?? "(Untitled event)",
                    startDate: ev.startDate,
                    endDate: ev.endDate,
                    calendarTitle: ev.calendar?.title ?? "Calendar",
                    isAllDay: ev.isAllDay
                )
            }
    }

    public func createEvent(title: String, startDate: Date, endDate: Date, notes: String? = nil) throws {
        guard accessState() == .authorized else {
            throw LCCError.invalidData("Calendar access is not authorized")
        }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = startDate
        event.endDate = endDate
        event.notes = notes
        event.calendar = store.defaultCalendarForNewEvents
        try store.save(event, span: .thisEvent, commit: true)
    }
}
