# Project plan: a CS2 demo analyzer for iPad

> The original plan, kept for history. The server described here was removed on 2026-12-19, the app parses demos only on the device.

The parser is written in Rust as a separate library. First it works on the server, then the same code is connected to an iPad app in Swift and SwiftUI, so that demos can also be parsed offline.

## 1. General architecture

There is one data flow and two ways to get the JSON. The user chooses a .dem file on the iPad, and then the app either parses it locally with the built-in Rust library, or uploads it to the server and downloads ready JSON. In both cases the result is the same, and the app draws the map, the round timeline and the statistics.

An important principle: raw ticks are not given to the tablet. The parser extracts only what is needed in advance: rounds, kills, damage, grenades and thinned-out player positions with a step of 4 ticks (about 16 frames a second at 64 ticks a second).

## 2. Repository structure

One repository, three main parts: the shared parser library, the server and the app.

- `cs2-analyzer/`
  - `README.md`
  - `parser-core/`, the parser library in Rust, all the demo parsing logic
  - `ios-bridge/`, a Rust crate with a C interface to be called from Swift
  - `server/`, the server part, a thin wrapper over the library
  - `ios-app/`, the app
  - `docs/`, description of the JSON format and notes
  - `samples/`, small test demos and ready JSON files

## 3. Parser and server (Rust)

The main idea: all the parsing logic is in the parser-core library, which knows nothing about the server or iOS. It is called in two ways: by a server on Axum and Tokio, and later by the iPad app through the ios-bridge bridge. Stack: Rust (stable), the parser on the demoparser2 core (the crate parser), serde and serde\_json for JSON.

Rules for parser-core: no network input or output, no dependencies on Axum and Tokio, a file path or a byte stream in, serde structures out. Then it can be built both for the server and for iOS without changes. The structure of `parser-core/` is described in `docs/parser-doc.md`; the structure of the `server/` folder, the API routes, the parsing queue, storage, security, deployment and the server development stages are described in `docs/server-doc.md`.

Parsing is CPU-heavy, so on the server it runs through spawn\_blocking in Tokio, and on the iPad in a background task, so that the interface does not freeze. `parser-core` already has a progress callback (`Progress`): it is needed both by the server and by the indicator in the app. What to extract from a demo: the header (map, length), the events round\_start, round\_end, player\_death, player\_hurt, bomb\_planted, bomb\_defused, and snapshots of the state of all players with a step of 4 ticks. A detailed list of fields is below.

Data of the first version of the parser (all the players, without choosing one):

- A player snapshot at every fourth tick: position X, Y, Z; horizontal (yaw) and vertical (pitch) view angles; team (T or CT); health; alive or dead; current weapon.
- Events to tie everything to time: start and end of a round, kills (killer, victim, weapon, headshot), bomb plant and defuse.
- A step of 4 ticks gives about 16 frames a second. The JSON size with this step is estimated at 30–40 MB per match uncompressed, much less with compression and compact arrays. The exact numbers have to be measured on a real demo.
- Interpolation of the position and the view angle in the app is added later, only if the movement is not smooth enough. When interpolated, the angle crosses 360 degrees by the shortest way.
- Filtering by one player: not in the first version. Player statistics are included (the parser counts them).
- Grenades and the bomb (in the first version):
  - Grenade types: smoke, HE, flash, fire (incendiary and Molotov are not told apart), decoy.
  - For every grenade: who threw it, the type, the tick of the throw, the tick of the explosion or of the end of the effect, and the flight trajectory: positions X, Y, Z in every tick while the grenade is in the air.
  - CS2 demos have no separate bounce events, so grenade positions are written in every tick, and the bend of the trajectory after a hit on a wall or the floor is visible from the trajectory itself.
  - The effect after the explosion: smoke and fire have a duration and a point where they lie. The start tick, the end tick and the position are stored. The Molotov fire is not drawn separately, only the area around the point.
  - The bomb: the tick and position of the plant, who planted it, the tick of the defuse or the explosion, and who defused it. The position of a dropped bomb before the plant is in the first version.
  - Everything else visible in a match: start and end of a round with the winning side, the tick of the freeze time and the tick when the action starts, kills with the weapon, the headshot and the wallbang or through-smoke flag, damage, the event of a player being blinded by a flashbang.
  - Money, buys and the players' inventory are in the first version.

## 4. JSON format (the contract between the server and the app)

Make it first and fix it in `docs/format.md`. Readability by eye does not matter, so the format is compact: arrays of numbers instead of snapshot objects. Top level: `map`, `tickRate`, `players`, `rounds`. Every player has an id, a name, a team. Every round has a number, start and end ticks, the winning side, a `kills` list, a `grenades` list, a `positions` list. A kill has a tick, killer, victim, weapon, headshot, coordinates. Version the format with the `schemaVersion` field, so that the app and the server do not break each other.

The compact layout of snapshots (decision: the most efficient option by size and parsing speed):

- The ticks of one round are stored once as a shared `ticks` array with a step of 4 ticks. All the players use it, so the tick is not repeated in every entry.
- For every player in a round there are separate arrays of the same length as `ticks`: `x`, `y`, `z`, `yaw`, `pitch`, `hp`. The index in an array matches the index in `ticks`.
- Coordinates are stored as whole numbers in tenths of a game unit, angles as whole degrees or tenths of a degree, health as a whole number 0–100. Whole numbers are shorter and faster to parse than fractional ones.
- Alive or dead is not stored separately: hp equal to 0 means dead.
- Rarely changing values are not repeated in every snapshot. The team is stored once per player. Weapons are stored as a list of changes: pairs of a snapshot index and a weapon number, and the weapon names themselves are in the `weapons` dictionary at the top level.
- Events (kills, the bomb, start and end of a round) are stored as separate small lists with the tick in every entry, because there are few of them.
- The `schemaVersion` field stays mandatory, so that the format can change without breakage.

Grenades in the format: every grenade is a separate object in the round's `grenades` list with the fields `type` (a type number from a dictionary), `thrower` (player index), `throwTick`, `endTick`, and the arrays `ticks`, `x`, `y`, `z` for the flight trajectory (a point in every tick). The bomb is stored as a separate object `bomb` with the fields `plantTick`, `x`, `y`, `z`, `planter`, `endTick`, `endType` (explosion or defuse), `defuser`.

In Swift this turns into Codable structures with arrays of Int and Float. To draw by a snapshot index, the arrays are read directly, without going through objects.

## 5. The iPad app (Swift, SwiftUI)

The detailed specification of the app, the `ios-bridge` bridge and stages I0-I10 is in `docs/ipad-doc.md`; below is a short summary.

**The owner's decision of 2026-11-13 (`docs/ipad-doc.md`, sec. 8a): the app does no online parsing through the server**, only local parsing on the device through `ios-bridge`. The paragraph below describes the original plan with two sources; it is no longer relevant and is kept for history.

Stack: Swift 5.9 or newer, SwiftUI, Codable, URLSession, MVVM architecture. The minimum is iPadOS 17. The data source is hidden behind the DemoSource protocol with two implementations: LocalParser (a Rust library on the device, works offline) and RemoteParser (upload to the server). The user chooses the mode in the settings, and the app may suggest local parsing if there is no network.

Decision on versions: the minimum supported system is iPadOS 17. It covers all modern iPads: the tenth generation, Air from the third to M2, mini from the fifth, all the Pro models from 10.5 inches to M4. Only old models stuck on iPadOS 16 and lower are cut off. An app built with this minimum also works on newer versions, iPadOS 18, 26 and 27. The test device: an iPad of the seventh generation (A10 Fusion chip, 3 GB of memory, iPadOS 18 at most). It is weak, which makes it convenient for checking streaming parsing of demos and memory use. Build: Xcode 16.2 on macOS Sonoma 14.5 or newer, which you already have.

Project structure in Xcode:

- `App/CS2AnalyzerApp.swift`, the entry point.
- `Models/`, Codable structures: Match, Round, Player, Kill, Position. One to one with the JSON.
- `Networking/APIClient.swift`, uploading a file and getting the data through URLSession.
- `Networking/Endpoints.swift`, the addresses and the base URL of the server.
- `Storage/MatchStore.swift`, a local disk cache of downloaded JSON files, so as not to download again.
- `ViewModels/`, MatchListViewModel, MatchDetailViewModel, ReplayViewModel.
- `Views/MatchList/`, the list of matches and a button to upload a demo.
- `Views/MatchDetail/`, the summary, the score table, the list of rounds.
- `Views/Replay/`, the 2D view: the map, player dots, a timeline with a slider.
- `Views/Components/`, shared elements: a player chip, a weapon icon.
- `Resources/Maps/`, radar images of the maps and their calibration (scale and offset to convert game coordinates to pixels).
- `Tests/`, decoding tests on the JSON examples from `samples/`.

On an iPad it is convenient to use NavigationSplitView: matches and rounds on the left, details and the replay on the right.

## 6. What to learn

- Swift and SwiftUI: state, `@Observable`, navigation.
- Codable and work with JSON.
- async/await and URLSession, uploading large files with an upload task.
- Drawing: Canvas in SwiftUI for the map and trajectories.
- Rust: ownership and borrowing, error handling, serde; async and Tokio; the Axum web framework.
- The Source 2 demo format and CS2 events, the source code and documentation of demoparser2.
- Converting game coordinates to map radar coordinates.
- The basics of Docker and deployment to a VPS.

## 7. Stages of work

The app stages (5-9, 11-13) are detailed in `docs/ipad-doc.md`, sec. 14 (stages I0-I10).

1. Preparation. Download a couple of your own demos, install Xcode and Rust with rustup, create a repository.
2. Parser. Create a Cargo workspace and the parser-core library, extract kills and rounds from one demo and print them to the console with a small test program.
3. JSON contract. Describe the format, get a file for one demo, put it in `samples/`.
4. API. Wrap the parser in Axum, add uploading and serving JSON, check with curl (detailed stages: `docs/server-doc.md`, sec. 17).
5. App skeleton. Codable models, decoding a JSON example from the resources, a list of rounds.
6. Network. Connect APIClient (RemoteParser), uploading a demo and downloading the data.
7. Statistics. A table of players: kills, deaths, damage, headshots.
8. Round replay. The map radar, player dots by ticks, a time slider, kill events.
9. Polishing. Cache, network errors, a processing indicator, icons.
10. Server deployment. One static binary or Docker, a VPS, HTTPS, an upload size limit (details: `docs/server-doc.md`, sec. 15).
11. Bridge for iOS. Build ios-bridge as a static library for iOS and the simulator (targets aarch64-apple-ios and aarch64-apple-ios-sim), describe the C interface with a header, package it into an XCFramework.
12. Local parsing. Implement LocalParser in Swift: choosing a .dem file, calling the library in a background task, a progress indicator, saving the JSON to the cache.
13. Offline mode. A source switch in the settings (local or server), an automatic fallback to local parsing without a network, measurements of memory and time on a real iPad.

## 8. Risks and advice

- CS2 demos weigh hundreds of megabytes: a size limit and background processing are needed.
- The demo format changes after game updates, so update the demoparser2 dependency in Cargo.toml and keep test demos.
- Start with one map, for example de\_mirage, and calibrate the radar for it.
- First make the app on a ready JSON example without waiting for the server: this way both stages go in parallel.
- Add authorization, at least with a simple token, before opening the server to the internet (details and the other server risks: `docs/server-doc.md`, sec. 11 and 16).

## 9. What comes after the first version

Parsing right on the iPad: the same Rust code is built as a static library for iOS and called from Swift through a C interface; heat maps, analysis of grenades and line-ups, comparing rounds, exporting clips of moments.
