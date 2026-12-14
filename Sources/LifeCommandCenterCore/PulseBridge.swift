import Foundation

/// Reads ProjectPulse (`dist/status.json`) and Daily Pulse (`~/DAILY_BRIEF.md`) metadata.
public enum PulseBridge {
    private struct RawSnapshot: Decodable {
        struct Metrics: Decodable {
            let localGit: Int?
            let attention: Int?
            let portfolio: Int?
        }

        struct Repo: Decodable {
            let name: String
            let branch: String?
            let state: String?
            let changes: Int?
            let lastCommitRelative: String?
            let lastMessage: String?
        }

        let generatedAt: String?
        let metrics: Metrics?
        let projects: [Repo]?
        let automations: [Repo]?
    }

    public static func defaultStatusURL() -> URL {
        if let env = ProcessInfo.processInfo.environment["LCC_PULSE_STATUS_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return URL(fileURLWithPath: env)
        }
        return URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Workspace/10-19_Operations/13_project-pulse/dist/status.json")
    }

    public static func defaultDailyBriefURL() -> URL {
        if let env = ProcessInfo.processInfo.environment["LCC_DAILY_BRIEF_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return URL(fileURLWithPath: env)
        }
        return URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("DAILY_BRIEF.md")
    }

    public static func isFinanceSensitive(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.contains("controle-financeiro")
            || lower.contains("financas-2026")
            || lower.contains("financas")
    }

    public static func load(
        statusURL: URL? = nil,
        briefURL: URL? = nil,
        now: Date = Date(),
        timeZone: TimeZone = TideEngine.fortalezaTimeZone
    ) -> PulseSnapshotSummary? {
        let resolvedStatusURL = statusURL ?? defaultStatusURL()
        let resolvedBriefURL = briefURL ?? defaultDailyBriefURL()

        guard let data = try? Data(contentsOf: resolvedStatusURL),
              let raw = try? JSONDecoder().decode(RawSnapshot.self, from: data) else {
            return nil
        }

        let projects = (raw.projects ?? []).map {
            PulseRepoItem(
                name: $0.name,
                branch: $0.branch ?? "—",
                state: $0.state ?? "unknown",
                changes: $0.changes ?? 0,
                kind: "Project",
                lastCommitRelative: $0.lastCommitRelative,
                lastMessage: $0.lastMessage
            )
        }
        let automations = (raw.automations ?? []).map {
            PulseRepoItem(
                name: $0.name,
                branch: $0.branch ?? "—",
                state: $0.state ?? "unknown",
                changes: $0.changes ?? 0,
                kind: "Automation",
                lastCommitRelative: $0.lastCommitRelative,
                lastMessage: $0.lastMessage
            )
        }

        let allRepos = projects + automations
        let attentionRepos = allRepos
            .filter { $0.state == "attention" }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let attrs = try? FileManager.default.attributesOfItem(atPath: resolvedStatusURL.path)
        let modDate = attrs?[.modificationDate] as? Date
        let isStale: Bool
        if let modDate {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            isStale = !cal.isDate(modDate, inSameDayAs: now)
        } else {
            isStale = true
        }

        var briefTitle: String?
        var briefGeneratedAt: String?
        if let briefText = try? String(contentsOf: resolvedBriefURL, encoding: .utf8) {
            let lines = briefText.components(separatedBy: .newlines)
            briefTitle = lines.first(where: { $0.hasPrefix("# ") }).map { String($0.dropFirst(2)) }
            briefGeneratedAt = lines.first(where: { $0.hasPrefix("> Generated at") }).map { String($0.dropFirst(2)) }
        }

        return PulseSnapshotSummary(
            generatedAt: raw.generatedAt ?? "unknown",
            localGit: raw.metrics?.localGit ?? allRepos.count,
            attentionCount: raw.metrics?.attention ?? attentionRepos.count,
            portfolioCount: raw.metrics?.portfolio ?? 0,
            attentionRepos: attentionRepos,
            allRepos: allRepos,
            isStale: isStale,
            briefTitle: briefTitle,
            briefGeneratedAt: briefGeneratedAt
        )
    }
}
