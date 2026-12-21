# AGENTS.md — Life Command Center

Apple-native personal daily command center (Swift 6.2 · macOS 26+ Tahoe · zero third-party/network dependencies; one local-path Apple-only brand kit).

## Folder layout

| Path | Purpose |
|---|---|
| `Package.swift` | SwiftPM manifest (`LifeCommandCenterCore`, `life-cc`, `LifeCommandCenterApp`, `LifeCommandCenterCoreTests`; zero third-party/network dependencies; one local-path Apple-only brand kit: `gmt-brand-kit`) |
| `Sources/LifeCommandCenterCore/` | Core engines (`TideEngine`, `WeatherService`, `ConditionsAndNudgeEngine`, `StateStore`, `CalendarBridge`, `NativeAppsBridge`, `Models`) + `Resources/tides2026.json`. `NativeAppsBridge` scans `~/Applications/my-apps` apps, launchers, and CLI tools for System Cockpit. |
| `Sources/LifeCommandCenterCLI/` | `life-cc` CLI executable |
| `Sources/LifeCommandCenterApp/` | SwiftUI + Swift Charts + EventKit `LifeCommandCenter.app` |
| `Tests/LifeCommandCenterCoreTests/` | XCTest suite covering DNPVN tide math, verdicts, state persistence, shoulder unlock, and 7-day rollups |
| `scripts/` | App bundle packaging (`build_app.sh`) |
| `docs/` | Reports & upgrade comparison (`docs/APPLE_NATIVE_UPGRADE.md`) |
| `dist/` | Built `LifeCommandCenter.app` and `life-cc` binary (gitignored) |

## Rules & Verification

1. **Zero third-party/network dependencies; one local-path Apple-only brand kit:** Use Apple frameworks (`Foundation`, `SwiftUI`, `Charts`, `EventKit`, `AppKit`) plus the local-path `gmt-brand-kit` package (`GMTBrandKit`). No npm, Node, Python, remote SwiftPM packages, or third-party Swift packages.
2. **Safe resource loading in standalone CLIs:** Never invoke unconditional `Bundle.module` inside library code linked by `dist/life-cc`; keep `TideEngine.resolveTideJSONURL` probing safe `Bundle(url:)` / app bundle / repo paths.
3. Keep paths portable (`~/` or relative; never hardcode `/Users/<name>/`).
4. Verify every change:
   ```zsh
   swift test
   make lint-paths
   ./scripts/build_app.sh
   ~/Workspace/10-19_Operations/11_mac-config/install-my-apps.sh --build --write
   ```
