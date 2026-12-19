# CS2 Replay Analyzer

An iPad app that turns a Counter-Strike 2 demo (`.dem`) into a 2D replay with statistics. The demo is parsed on the device: no internet, no server and no game needed.

| Match | Round |
|---|---|
| ![Match screen: two team tables with statistics](docs/images/map-info.png) | ![Round screen: winner, reason and two team tables](docs/images/round-info.png) |

The replay screen is not shown here: it contains the game's radar images, which belong to Valve.

## What it does

- **Import:** opens a `.dem` from Files, with progress and instant cancelling. A full match (410 MB) takes about 25 seconds on an iPad 7, then it opens from the cache.
- **Statistics:** two team tables for the match and for every round: kills, assists, deaths, ADR, KAST, opening duels, clutches.
- **2D replay:** player movement, view angles, health, weapons and ammo, grenades with smoke and fire areas, the bomb, the kill feed and the in-game timer; speed from 0.25× to 3×.
- **Layers and selection:** grenades, labels, kill lines and panels can be switched off; a team or single players can be highlighted.
- **Drawing:** pen, line, square, circle and eraser over the running replay.

## How it works

```mermaid
flowchart LR
    A[".dem file"] --> B["demoparser2<br/>(changed copy)"] --> C["parser-core"] --> D["ios-bridge<br/>(C interface)"] --> E["SwiftUI app"]
```

| Folder | Contents |
|---|---|
| `ios-app/` | The iPad app: Swift, SwiftUI, no third-party packages |
| `ios-bridge/` | C interface that connects the parser to Swift |
| `parser-core/` | Rust library: demo → compact JSON |
| `third_party/demoparser/` | Changed copy of [demoparser2](https://github.com/LaihoE/demoparser) (MIT); the changes are listed in its [README](third_party/demoparser/README.md) |
| `samples/` | Reference result for the parser tests |
| `docs/` | Documents |

## Build

You need a Mac with Xcode 16.2, [Rust](https://rustup.rs) (tested with 1.89) and an iPad or a simulator with iPadOS 17 or newer.

1. Install the Rust targets and the header generator:

   ```bash
   rustup target add aarch64-apple-ios aarch64-apple-ios-sim
   cargo install cbindgen
   ```

2. Add the radar images. They are not in the repository; [Resources/Maps/README.md](ios-app/CS2Analyzer/Resources/Maps/README.md) says where to get them. Without them everything except the replay screen works.
3. Open `ios-app/CS2Analyzer.xcodeproj`, choose your own team in Signing & Capabilities and run. Xcode builds the Rust part by itself.

## Tests

```bash
cargo test --release -p parser-core -p ios-bridge
```

The app tests run from Xcode (`⌘U`) on a simulator. Demos are too large for git, so the tests that need one are skipped without it.

## Limits

- The parser is checked on two demos (Mirage and Ancient); overtime and pauses are not checked.
- On the 16 other maps with a calibration the player positions are not checked on real matches.
- Nuke, Train and Vertigo show both levels on the picture of the upper one.

## Documents

| Document | About |
|---|---|
| [overview-uk.md](docs/overview-uk.md) | Overview of the project, in Ukrainian |
| [summary.md](docs/summary.md) | Current state and what is left |
| [history.md](docs/history.md) | What every PR did |
| [ipad-doc.md](docs/ipad-doc.md) | Specification of the app and the bridge |
| [parser-doc.md](docs/parser-doc.md) | Specification of the parser |
| [format.md](docs/format.md) | JSON format |
| [measurements.md](docs/measurements.md) | Time and memory |
| [improvement-plan.md](docs/improvement-plan.md) | Possible improvements, not started |
| [archive/](docs/archive) | Finished plans and research |
