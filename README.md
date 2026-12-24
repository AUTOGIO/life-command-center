# Life Command Center

100% Apple-native personal command center (Swift 6.2 · macOS 26 Tahoe · zero third-party/network dependencies; one local-path Apple-only brand kit) featuring `LifeCommandCenter.app` (SwiftUI + Swift Charts + EventKit) and the `life-cc` CLI.

## Capabilities

- **DNPVN 2026 Tide Engine (`TideEngine`)**: Embedded 1,411-event Brazilian Navy Porto de Cabedelo (Carta 830, 44 harmonic components, UTC-3) table with $O(\log n)$ binary search and cosine interpolation.
- **Live Open-Meteo Wind (`WeatherService`)**: Async wind, gusts, direction, temperature, and 48-hour forecast in knots with custom GO KITE / GYM / TOO GUSTY / REPAIR verdict logic.
- **Persistent State (`StateStore`)**: Atomic JSON storage at `~/Library/Application Support/LifeCommandCenter/state.json` (override with `LCC_STATE_PATH` or `--state-path`), habits + streaks + 28-day heatmap, shoulder recovery lock on Muay Thai, AI project timer & session history, mood & notes, and real 7-day weekly rollups.
- **macOS Integrations**: Read-only `EventKit` Calendar bridge (`CalendarBridge`) for today's macOS events plus System Cockpit launcher (`NativeAppsBridge`) for `~/Applications/my-apps` apps, `launchers/*.command`, and `bin/` tools.
- **Command Center**: A sidebar, interactive 2D tide and wind chart, 28-day habit heatmap, seven-day review, activity table, and day inspector share a date and habit selection. Tide is shown for today and wind for dates covered by the downloaded forecast. The activity table currently contains up to 28 days, including when 90D is selected; historical condition windows are not recorded.

The isolated `#Preview` fixtures live in `Sources/LifeCommandCenterApp/CommandCenterPreviews.swift` and do not fetch network data. Xcode may require `ENABLE_DEBUG_DYLIB=YES` to render previews for the SwiftPM executable target.

## Quick Start (Installed `my-apps` Runner)

- **App bundle:** `~/Applications/my-apps/LifeCommandCenter.app`
- **CLI binary:** `~/Applications/my-apps/bin/life-cc`

```zsh
open ~/Applications/my-apps/LifeCommandCenter.app
life-cc status [--offline] [--json]
life-cc kite [--offline] [--json]
life-cc tide [--date YYYY-MM-DD]
life-cc habits [toggle <id> | add "Name" | remove <id>]
life-cc projects [add "Name" --priority high | remove <id>]
life-cc session [start <id> | stop | status]
life-cc shoulder [minus | heal | set <days>]
life-cc week [--json]
life-cc apps [--json]
life-cc open <name>
life-cc reminders [lists | add <title> | done <id> | create-list <name> | delete-list <name>]
```

## Build, Test & Re-install

```zsh
swift test
make lint-paths
./scripts/build_app.sh                              # outputs dist/LifeCommandCenter.app and dist/life-cc
~/Workspace/10-19_Operations/11_mac-config/install-my-apps.sh --build --write
```

Upgrade comparison: [`docs/APPLE_NATIVE_UPGRADE.md`](docs/APPLE_NATIVE_UPGRADE.md).
