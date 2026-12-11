import Foundation

/// Pure logic for GO KITE / GYM verdicts, daily schedule blocks, and time-aware nudges.
public enum ConditionsAndNudgeEngine {
    public static let scheduleBlocks: [ScheduleBlock] = [
        ScheduleBlock(time: "23:00", name: "Sleep", icon: "🌙", detail: "Target bedtime", startHour: 23, startMinute: 0, endHour: 7, endMinute: 0),
        ScheduleBlock(time: "07:00", name: "Wake up", icon: "☀️", detail: "Morning begins", startHour: 7, startMinute: 0, endHour: 8, endMinute: 0),
        ScheduleBlock(time: "08:00", name: "Breakfast", icon: "🍳", detail: "Fuel up", startHour: 8, startMinute: 0, endHour: 9, endMinute: 0),
        ScheduleBlock(time: "09:00", name: "Physical block", icon: "⚡", detail: "Gym or Kite", startHour: 9, startMinute: 0, endHour: 12, endMinute: 0),
        ScheduleBlock(time: "12:00", name: "Recovery / Lunch", icon: "🥗", detail: "Rest & refuel", startHour: 12, startMinute: 0, endHour: 14, endMinute: 0),
        ScheduleBlock(time: "14:00", name: "AI Projects", icon: "🤖", detail: "Deep work", startHour: 14, startMinute: 0, endHour: 18, endMinute: 0),
        ScheduleBlock(time: "18:00", name: "Free / Dog time", icon: "🐕", detail: "Wind down", startHour: 18, startMinute: 0, endHour: 20, endMinute: 0),
        ScheduleBlock(time: "20:00", name: "Dinner / Relax", icon: "🍽️", detail: "Evening routine", startHour: 20, startMinute: 0, endHour: 23, endMinute: 0),
    ]

    public static func currentBlockIndex(
        at date: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.hour, .minute], from: date)
        let totalMins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)

        for (i, b) in scheduleBlocks.enumerated() {
            let start = b.startHour * 60 + b.startMinute
            var end = b.endHour * 60 + b.endMinute
            if end <= start { end += 24 * 60 }
            let adjusted = totalMins < start ? totalMins + 24 * 60 : totalMins
            if adjusted >= start && adjusted < end {
                return i
            }
        }
        return -1
    }

    public static func evaluateConditions(
        settings: LCCSettings,
        wind: WindCurrent?,
        tide: TideReading?
    ) -> ConditionsVerdict {
        let kiteReady = settings.kiteStatus == .ready
        let tideOk = tide.map { $0.height <= settings.maxTideM }

        guard let wind else {
            if !kiteReady {
                return ConditionsVerdict(
                    state: .blocked,
                    headline: "GYM",
                    badgeText: "REPAIR",
                    reason: "Kites are marked in repair · Gym block is active",
                    kiteReady: false,
                    windOk: nil,
                    gustsOk: nil,
                    tideOk: tideOk
                )
            }
            return ConditionsVerdict(
                state: .checking,
                headline: "CHECKING",
                badgeText: "OFFLINE",
                reason: tide.map { "Tide \($0.formattedHeight) (\($0.trend.label)) · waiting for Open-Meteo wind" }
                    ?? "Waiting for wind & tide conditions",
                kiteReady: kiteReady,
                windOk: nil,
                gustsOk: nil,
                tideOk: tideOk
            )
        }

        let windOk = wind.speedKt >= settings.minWindKt
        let gustsOk = wind.gustsKt <= settings.maxGustsKt
        let resolvedTideOk = tideOk ?? true

        if !kiteReady {
            return ConditionsVerdict(
                state: .blocked,
                headline: "GYM",
                badgeText: "REPAIR",
                reason: "Kites are still marked in repair · Gym block is active",
                kiteReady: false,
                windOk: windOk,
                gustsOk: gustsOk,
                tideOk: tideOk
            )
        }

        if windOk && gustsOk && resolvedTideOk {
            let tideText = tide.map { " · Tide \($0.formattedHeight)" } ?? ""
            return ConditionsVerdict(
                state: .go,
                headline: "KITE",
                badgeText: "GO KITE",
                reason: "\(wind.speedKt) kt \(wind.directionLabel) · Gusts \(wind.gustsKt) kt\(tideText)",
                kiteReady: true,
                windOk: true,
                gustsOk: true,
                tideOk: tideOk
            )
        }

        var reasons: [String] = []
        if !windOk { reasons.append("Wind \(wind.speedKt) kt (need \(settings.minWindKt)+)") }
        if !gustsOk { reasons.append("Gusts \(wind.gustsKt) kt (max \(settings.maxGustsKt))") }
        if !resolvedTideOk, let tide {
            reasons.append("Tide \(tide.formattedHeight) (max \(settings.maxTideM)m)")
        }

        let badge = (windOk && !gustsOk) ? "TOO GUSTY" : "GYM DAY"
        return ConditionsVerdict(
            state: .nogo,
            headline: "GYM",
            badgeText: badge,
            reason: reasons.isEmpty ? "Conditions not met" : reasons.joined(separator: " · "),
            kiteReady: true,
            windOk: windOk,
            gustsOk: gustsOk,
            tideOk: tideOk
        )
    }

    public static func buildNudge(
        at date: Date = Date(),
        state: LCCState,
        verdict: ConditionsVerdict?,
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> NudgeItem {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let hour = cal.component(.hour, from: date)
        let dateKey = StateStore.dateKey(for: date, timeZone: timeZone)
        let doneSet = Set(state.habitLog[dateKey] ?? [])
        let available = state.habits.filter { !$0.blocked }
        let doneAvail = available.filter { doneSet.contains($0.id) }.count
        let allDone = doneAvail == available.count
        let kiteGo = verdict?.state == .go

        var tags: [String] = []
        let icon: String
        let message: String

        switch hour {
        case 6..<8:
            icon = "☀️"
            message = "Good morning! Fuel up first, then the physical block."
        case 8..<9:
            icon = "🍳"
            message = "Breakfast time. Check conditions — today is a gym or kite decision."
            if kiteGo { tags.append("🪁 Wind is good") }
        case 9..<12:
            if kiteGo {
                icon = "🪁"
                message = "Verdict says KITE. Wind, gusts, tide, and kite status are aligned."
                tags.append("KITE")
            } else if state.settings.kiteStatus == .repair {
                icon = "🏋️"
                message = "Verdict says GYM. Kites are marked in repair."
                tags.append("GYM")
            } else {
                icon = "🏋️"
                message = "Verdict says GYM. Conditions are below the kite rule set."
                tags.append("GYM")
            }
            if state.settings.shoulderDaysLeft > 0 {
                tags.append("Shoulder: \(state.settings.shoulderDaysLeft)d left")
            }
        case 12..<14:
            icon = "🥗"
            message = "Recovery block. Rest, eat well, hydrate. AI projects start at 14:00."
        case 14..<18:
            icon = "🤖"
            if let active = state.activeSession {
                message = "Deep work in progress: \(active.projectName)"
                tags.append("⏱ Session active")
            } else {
                let top = state.projects.sorted { $0.priority.rank < $1.priority.rank }.first
                message = top.map { "AI project time. Top priority: \($0.name)" }
                    ?? "AI project time. Start a session from the Projects panel."
            }
        case 18..<20:
            icon = "🐕"
            message = "Evening block. Dog training is a great wind-down anchor."
            if !doneSet.contains("dogs") {
                tags.append("🐕 Not done yet")
            }
        case 20..<23:
            icon = "🌙"
            message = allDone
                ? "Winding down. All habits complete — great day!"
                : "Winding down. \(available.count - doneAvail) habit(s) still open."
        default:
            icon = "😴"
            message = hour >= 23
                ? "Time to sleep. Target: 7–8 hours."
                : "Early morning. Give yourself until 07:00."
        }

        return NudgeItem(icon: icon, message: message, tags: tags)
    }
}
