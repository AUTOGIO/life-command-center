import Foundation
import LifeCommandCenterCore
import UserNotifications

@MainActor
final class NotificationManager {
    static let shared = NotificationManager()
    private var lastNotifiedVerdictDateKey: String?

    private var hasBundleIdentifier: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    func requestAuthorization() async -> Bool {
        guard hasBundleIdentifier else { return false }
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func notifyKiteGoIfNeeded(verdict: ConditionsVerdict, wind: WindCurrent?, tide: TideReading?, enabled: Bool) {
        guard enabled, hasBundleIdentifier, verdict.state == .go else { return }
        let todayKey = StateStore.dateKey()
        guard lastNotifiedVerdictDateKey != todayKey else { return }
        lastNotifiedVerdictDateKey = todayKey

        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "GO KITE — Cabedelo Conditions Aligned"
        let windPart = wind.map { "\($0.speedKt) kt \($0.directionLabel) (gusts \($0.gustsKt) kt)" } ?? "Wind OK"
        let tidePart = tide.map { " · Tide \($0.formattedHeight)" } ?? ""
        content.body = "\(windPart)\(tidePart)"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "lcc-kite-go-\(todayKey)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }
}
