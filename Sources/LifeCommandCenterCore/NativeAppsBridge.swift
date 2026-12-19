import Foundation

/// Discovers installed native macOS companions in `~/Applications/my-apps`.
public enum NativeAppsBridge {
    private static let fallbackKnownApps = [
        "Daily Pulse.app",
        "BEATS.app",
        "Financas2026.app",
        "LifeOSOrganizer.app",
        "PIOS.app",
        "MacBookAirBaseline.app",
        "MacHealthOS.app",
        "PixExtractor.app",
        "PixSimple.app",
        "WorkflowSuggester Pro.app",
        "YabaiToggle.app",
    ]

    private static let selfAppName = "LifeCommandCenter.app"
    private static let recentLimit = 12

    public static var recentOpenLimit: Int { recentLimit }

    public static func defaultRootURL() -> URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/my-apps", isDirectory: true)
    }

    public static func defaultMacHealthReportsURL() -> URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Reports/MacHealthOS", isDirectory: true)
    }

    public static func defaultBaselineReportsURL() -> URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Reports/MacBookAirBaseline", isDirectory: true)
    }

    /// App bundles only. Kept for callers that still want the original `.app` scan.
    public static func scanInstalled(in appsDir: URL? = nil) -> [InstalledAppItem] {
        scanCatalog(in: appsDir).filter { $0.kind == .app }
    }

    /// Apps, `launchers/*.command`, and `bin/` tools from the my-apps install root.
    public static func scanCatalog(in rootDir: URL? = nil) -> [InstalledAppItem] {
        let root = rootDir ?? defaultRootURL()
        let fm = FileManager.default
        var items: [InstalledAppItem] = []

        if let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            let apps = entries
                .filter { $0.pathExtension.lowercased() == "app" }
                .filter { $0.lastPathComponent != Self.selfAppName }
                .map { makeItem(url: $0, kind: .app, name: $0.deletingPathExtension().lastPathComponent) }
            items.append(contentsOf: apps)
        }

        let launchersDir = root.appendingPathComponent("launchers", isDirectory: true)
        if let entries = try? fm.contentsOfDirectory(at: launchersDir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            let launchers = entries
                .filter { $0.pathExtension.lowercased() == "command" }
                .map { makeItem(url: $0, kind: .launcher, name: $0.deletingPathExtension().lastPathComponent) }
            items.append(contentsOf: launchers)
        }

        let binDir = root.appendingPathComponent("bin", isDirectory: true)
        if let entries = try? fm.contentsOfDirectory(at: binDir, includingPropertiesForKeys: [.contentModificationDateKey, .isExecutableKey], options: [.skipsHiddenFiles]) {
            let tools = entries.compactMap { url -> InstalledAppItem? in
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else { return nil }
                return makeItem(url: url, kind: .tool, name: url.lastPathComponent)
            }
            items.append(contentsOf: tools)
        }

        if items.isEmpty {
            return fallbackKnownApps.map { name in
                let appURL = root.appendingPathComponent(name, isDirectory: true)
                return makeItem(
                    url: appURL,
                    kind: .app,
                    name: name.replacingOccurrences(of: ".app", with: ""),
                    isInstalled: fm.fileExists(atPath: appURL.path)
                )
            }
        }

        return items.sorted(by: catalogSort)
    }

    public static func filter(_ items: [InstalledAppItem], query: String) -> [InstalledAppItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return items }
        return items.filter { item in
            item.name.localizedCaseInsensitiveContains(trimmed)
                || item.kind.label.localizedCaseInsensitiveContains(trimmed)
                || item.category.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    public static func grouped(_ items: [InstalledAppItem]) -> [CompanionCategoryGroup] {
        let buckets = Dictionary(grouping: items, by: \.category)
        return CompanionCategory.allCases
            .sorted { $0.sortRank < $1.sortRank }
            .compactMap { category in
                guard let group = buckets[category], !group.isEmpty else { return nil }
                return CompanionCategoryGroup(category: category, items: group.sorted(by: catalogSort))
            }
    }

    public static func resolve(name: String, in items: [InstalledAppItem]) -> InstalledAppItem? {
        let needle = normalize(name)
        guard !needle.isEmpty else { return nil }
        if let exact = items.first(where: { normalize($0.name) == needle }) {
            return exact
        }
        let matches = items.filter { normalize($0.name).contains(needle) }
        return matches.count == 1 ? matches[0] : matches.first(where: { $0.kind == .app }) ?? matches.first
    }

    public static func category(for name: String) -> CompanionCategory {
        let key = normalize(name)
        if financeKeys.contains(where: { key.contains($0) }) { return .finance }
        if pixKeys.contains(where: { key.contains($0) }) { return .pix }
        if healthKeys.contains(where: { key.contains($0) }) { return .health }
        if businessKeys.contains(where: { key.contains($0) }) { return .business }
        if metalKeys.contains(where: { key.contains($0) }) { return .metal3D }
        if dailyKeys.contains(where: { key.contains($0) }) { return .dailyOps }
        return .other
    }

    public static func isFinanceItem(_ name: String) -> Bool {
        let key = normalize(name)
        return financeKeys.contains(where: { key.contains($0) }) || PulseBridge.isFinanceSensitive(name)
    }

    public static func lastInstallStamp(readmeURL: URL? = nil) -> String? {
        let url = readmeURL ?? defaultRootURL().appendingPathComponent("README.md")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: .newlines) {
            guard let range = line.range(of: " on ") else { continue }
            let stamp = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if stamp.range(of: #"^\d{4}-\d{2}-\d{2}"#, options: .regularExpression) != nil {
                return stamp.replacingOccurrences(of: ". Do not edit by hand.", with: "")
            }
        }
        return nil
    }

    public static func latestReportDate(in directory: URL) -> Date? {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        return entries.compactMap { url -> Date? in
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }.max()
    }

    public static func launch(_ item: InstalledAppItem) throws {
        guard item.isInstalled else {
            throw LCCError.missingResource("\(item.name) is not installed")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        switch item.kind {
        case .app, .launcher:
            process.arguments = [item.path]
        case .tool:
            process.arguments = ["-a", "Terminal", item.path]
        }
        try process.run()
    }

    public static func normalize(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: ".app", with: "")
            .replacingOccurrences(of: ".command", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
    }

    private static let financeKeys = [
        "financas", "controlefinanceiro", "financeiropainel", "financeirosincronizar", "ledgersnip",
    ]
    private static let pixKeys = ["pix"]
    private static let healthKeys = ["machealth", "macbookairbaseline", "siliconbenchmark"]
    private static let businessKeys = ["fulofilo", "printfactory"]
    private static let metalKeys = [
        "gmc", "metalforge", "montecarlo", "tensormatmul", "workspaceconstellation",
        "objectcapture", "cashflowterrain", "receiptinflation", "notebook3d",
    ]
    private static let dailyKeys = [
        "dailypulse", "beats", "lifeos", "pios", "workflowsuggester", "yabai",
        "lifecc", "mycheat", "snipcapture", "hardwaretour",
    ]

    private static func makeItem(
        url: URL,
        kind: CompanionKind,
        name: String,
        isInstalled: Bool = true
    ) -> InstalledAppItem {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return InstalledAppItem(
            name: name,
            path: url.path,
            isInstalled: isInstalled,
            kind: kind,
            category: category(for: name),
            bundleVersion: kind == .app ? bundleVersion(at: url) : nil,
            modifiedAt: values?.contentModificationDate,
            isFinanceLauncher: isFinanceItem(name)
        )
    }

    private static func bundleVersion(at appURL: URL) -> String? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let dict = NSDictionary(contentsOf: plistURL) else { return nil }
        if let short = dict["CFBundleShortVersionString"] as? String, !short.isEmpty {
            return short
        }
        return dict["CFBundleVersion"] as? String
    }

    private static func catalogSort(_ lhs: InstalledAppItem, _ rhs: InstalledAppItem) -> Bool {
        if lhs.name == "Daily Pulse" && rhs.name != "Daily Pulse" { return true }
        if rhs.name == "Daily Pulse" && lhs.name != "Daily Pulse" { return false }
        if lhs.kind != rhs.kind {
            return kindRank(lhs.kind) < kindRank(rhs.kind)
        }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    private static func kindRank(_ kind: CompanionKind) -> Int {
        switch kind {
        case .app: return 0
        case .launcher: return 1
        case .tool: return 2
        }
    }
}
