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

    public static func scanInstalled(in appsDir: URL? = nil) -> [InstalledAppItem] {
        let dir = appsDir ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/my-apps", isDirectory: true)
        let fm = FileManager.default

        if let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            let discovered = entries
                .filter { $0.pathExtension.lowercased() == "app" }
                .filter { $0.lastPathComponent != "LifeCommandCenter.app" }
                .map { url in
                    InstalledAppItem(
                        name: url.deletingPathExtension().lastPathComponent,
                        path: url.path,
                        isInstalled: true
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.name == "Daily Pulse" && rhs.name != "Daily Pulse" { return true }
                    if rhs.name == "Daily Pulse" && lhs.name != "Daily Pulse" { return false }
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }
            if !discovered.isEmpty {
                return discovered
            }
        }

        return fallbackKnownApps.map { name in
            let appURL = dir.appendingPathComponent(name, isDirectory: true)
            return InstalledAppItem(
                name: name.replacingOccurrences(of: ".app", with: ""),
                path: appURL.path,
                isInstalled: fm.fileExists(atPath: appURL.path)
            )
        }
    }
}
