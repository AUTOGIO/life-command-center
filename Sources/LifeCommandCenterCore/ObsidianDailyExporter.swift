import Foundation

/// Exports daily habits, conditions, mood, notes, and non-finance deep-work sessions to Obsidian 31_work-vault.
public enum ObsidianDailyExporter {
    public struct ExportResult: Equatable, Sendable {
        public let url: URL
        public let sectionMarkdown: String
        public let wrote: Bool
    }

    public static let sectionHeader = "## Life Command Center"

    public static func defaultVaultURL() -> URL {
        if let env = ProcessInfo.processInfo.environment["LCC_VAULT_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return URL(fileURLWithPath: env)
        }
        return URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Workspace/30-39_Areas/31_work-vault", isDirectory: true)
    }

    public static func renderSection(
        state: LCCState,
        verdict: ConditionsVerdict?,
        wind: WindCurrent?,
        tide: TideReading?,
        date: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> String {
        let dateKey = StateStore.dateKey(for: date, timeZone: timeZone)
        let storeDone = Set(state.habitLog[dateKey] ?? [])
        let availableHabits = state.habits.filter { !$0.blocked }
        let completedNames = availableHabits.filter { storeDone.contains($0.id) }.map(\.name)

        var lines: [String] = [sectionHeader, ""]

        // Conditions line
        var condParts: [String] = []
        if let verdict {
            condParts.append("Verdict: **\(verdict.badgeText)**")
        }
        if let wind {
            condParts.append("Wind: \(wind.speedKt) kt \(wind.directionLabel) (gusts \(wind.gustsKt) kt)")
        }
        if let tide {
            let est = tide.isEstimated ? " (est)" : ""
            condParts.append("Tide: \(tide.formattedHeight) \(tide.trend.label)\(est)")
        }
        if !condParts.isEmpty {
            lines.append("- **Conditions:** \(condParts.joined(separator: " · "))")
        }

        // Mood & Habits
        let moodPart = state.dailyMood[dateKey].map { " · Mood: \($0)" } ?? ""
        let doneText = completedNames.isEmpty ? "none yet" : completedNames.joined(separator: ", ")
        lines.append("- **Habits (\(completedNames.count)/\(availableHabits.count)):** \(doneText)\(moodPart)")

        if state.settings.shoulderDaysLeft > 0 {
            lines.append("- **Shoulder Recovery:** \(state.settings.shoulderDaysLeft) day(s) remaining (Muay Thai locked)")
        }

        // Deep-work AI sessions (redact any finance-sensitive names)
        let daySessions = state.sessions.filter { $0.dateKey == dateKey }
        let safeSessions = daySessions.filter { !PulseBridge.isFinanceSensitive($0.projectName) }
        if !safeSessions.isEmpty {
            var totalsByProject: [String: Int] = [:]
            for s in safeSessions {
                totalsByProject[s.projectName, default: 0] += s.durationSeconds
            }
            let summary = totalsByProject.keys.sorted().map { name -> String in
                let mins = max(1, (totalsByProject[name] ?? 0) / 60)
                return "\(name) (\(mins)m)"
            }.joined(separator: ", ")
            let totalMins = safeSessions.reduce(0) { $0 + $1.durationSeconds } / 60
            lines.append("- **AI Deep Work (\(totalMins)m):** \(summary)")
        }

        if let notes = state.dailyNotes[dateKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !notes.isEmpty {
            let redacted = redactUnsafeText(notes)
            lines.append("- **Notes:** \(redacted)")
        }

        return lines.joined(separator: "\n")
    }

    @discardableResult
    public static func exportDay(
        state: LCCState,
        verdict: ConditionsVerdict?,
        wind: WindCurrent?,
        tide: TideReading?,
        date: Date = Date(),
        vaultURL: URL? = nil,
        dryRun: Bool = false,
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) throws -> ExportResult {
        let root = vaultURL ?? defaultVaultURL()
        let dateKey = StateStore.dateKey(for: date, timeZone: timeZone)
        let dailyDir = root.appendingPathComponent("10-daily", isDirectory: true)
        let noteURL = dailyDir.appendingPathComponent("\(dateKey).md")

        let section = renderSection(
            state: state,
            verdict: verdict,
            wind: wind,
            tide: tide,
            date: date,
            timeZone: timeZone
        )

        let existing = (try? String(contentsOf: noteURL, encoding: .utf8)) ?? defaultDailyNote(dateKey: dateKey)
        let updated = upsertSection(in: existing, section: section)

        if !dryRun {
            try FileManager.default.createDirectory(at: dailyDir, withIntermediateDirectories: true)
            let data = Data((updated.hasSuffix("\n") ? updated : updated + "\n").utf8)
            try data.write(to: noteURL, options: .atomic)
        }

        return ExportResult(url: noteURL, sectionMarkdown: section, wrote: !dryRun)
    }

    public static func upsertSection(in markdown: String, section: String) -> String {
        let lines = markdown.components(separatedBy: .newlines)
        guard let startIdx = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == sectionHeader }) else {
            let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? section + "\n" : trimmed + "\n\n" + section + "\n"
        }

        var endIdx = lines.count
        for i in (startIdx + 1)..<lines.count {
            if lines[i].hasPrefix("## ") {
                endIdx = i
                break
            }
        }

        var result: [String] = []
        result.append(contentsOf: lines[..<startIdx])
        result.append(contentsOf: section.components(separatedBy: .newlines))
        if endIdx < lines.count {
            result.append("")
            result.append(contentsOf: lines[endIdx...])
        }
        return result.joined(separator: "\n")
    }

    private static func defaultDailyNote(dateKey: String) -> String {
        """
        ---
        type: daily
        date: \(dateKey)
        machine: MacBook_Air
        tags: [daily]
        ---

        # \(dateKey)

        ## Focus

        ## AI Sessions

        """
    }

    private static func redactUnsafeText(_ text: String) -> String {
        var out = text
        let home = NSHomeDirectory()
        if !home.isEmpty {
            out = out.replacingOccurrences(of: home, with: "$HOME")
        }
        if PulseBridge.isFinanceSensitive(out) {
            return "[redacted finance reference]"
        }
        return out
    }
}
