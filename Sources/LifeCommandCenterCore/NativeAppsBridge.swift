import Foundation

/// Discovers installed native macOS companions in `~/Applications/my-apps`.
public enum NativeAppsBridge {
    private static let knownApps = [
        "BEATS.app",
        "Financas2026.app",
        "LifeOSOrganizer.app",
        "PIOS.app",
        "Daily Pulse.app",
        "MacBookAirBaseline.app",
        "PixExtractor.app",
        "WorkflowSuggester Pro.app",
        "YabaiToggle.app",
    ]

    public static func scanInstalled(in appsDir: URL? = nil) -> [InstalledAppItem] {
        let dir = appsDir ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/my-apps", isDirectory: true)
        let fm = FileManager.default
        return knownApps.map { name in
            let appURL = dir.appendingPathComponent(name, isDirectory: true)
            return InstalledAppItem(
                name: name.replacingOccurrences(of: ".app", with: ""),
                path: appURL.path,
                isInstalled: fm.fileExists(atPath: appURL.path)
            )
        }
    }
}
