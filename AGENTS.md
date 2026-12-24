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

## Command Center interface

- Use a collapsible 220–240 pt sidebar, a center canvas at least 600 pt wide, and a 280–320 pt inspector. Share an `@Observable` selection for date, feed and habit across the chart, heatmap, activity log and inspector.
- Provide workspace navigation and a feed/habit registry; use a single toolbar with time ranges, feed filters, search, freshness and inspector toggle. Compose a three-tier canvas: interactive tide/wind chart, 28-day habit heatmap and 7-day review, and a compact synchronized activity table.
- Use charcoal canvas, slate-black cards, subtle 1 pt borders and muted gridlines, cyan for optimal signals and amber for gusts and warnings. Use monospaced digits for numeric data.
- Keep visualizations in 2D Swift Charts. Do not add Chart3D, SurfacePlot, Metal viewports, shaders, HealthKit, ECG or CPAP views.
- UI verification requires a zero-error Xcode build, affected tests, and inspection of isolated chart, heatmap/review and full-shell previews.
