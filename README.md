# Life Command Center

100% Apple-native personal command center (Swift 6.2 · macOS 26 Tahoe · Zero external dependencies) featuring `LifeCommandCenter.app` (SwiftUI + Swift Charts + EventKit) and the `life-cc` CLI.

## Capabilities

- **DNPVN 2026 Tide Engine (`TideEngine`)**: Embedded 1,411-event Brazilian Navy Porto de Cabedelo (Carta 830, 44 harmonic components, UTC-3) table with $O(\log n)$ binary search and cosine interpolation.
- **Live Open-Meteo Wind (`WeatherService`)**: Async wind, gusts, direction, temperature, and 48-hour forecast in knots with custom GO KITE / GYM / TOO GUSTY / REPAIR logic.
- **Persistent State (`StateStore`)**: Atomic JSON storage (`~/Library/Application Support/LifeCommandCenter/state.json`), 4 habits + streak counter + 28-day heatmap, shoulder recovery lock on Muay Thai, AI project timer & session history, mood & notes, and real 7-day weekly review metrics.
- **macOS Integrations**: Read-only `EventKit` Calendar bridge for today's macOS events plus 1-click launcher for installed `~/Applications/my-apps` native companion apps.

## Build & Run

```bash
swift build
swift test
./scripts/build_app.sh   # outputs dist/LifeCommandCenter.app and dist/life-cc
```

Install into `my-apps`:

```bash
install-my-apps.sh --write
```

### CLI Usage (`life-cc`)

```bash
life-cc status [--offline] [--json]
life-cc kite [--offline] [--json]
life-cc tide [--date YYYY-MM-DD]
life-cc habits [toggle gym|kite|muay|dogs]
life-cc projects [add "Name" --priority high | remove <id>]
life-cc session [start <id> | stop | status]
life-cc shoulder [minus | heal | set <days>]
life-cc week [--json]
```

Upgrade comparison: [`docs/APPLE_NATIVE_UPGRADE.md`](docs/APPLE_NATIVE_UPGRADE.md).
