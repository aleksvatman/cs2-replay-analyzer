# The iPad app: specification and stages

This document describes the iPad app (Swift, SwiftUI) and the `ios-bridge` bridge for local parsing. Sources: `docs/archive/plan.md` (general plan, sec. 1, 5-7), `docs/format.md` (JSON contract), `docs/parser-doc.md` (parser), `docs/server-doc.md` (server API), `docs/measurements.md` (measurements). Only what the app needs is here; the details of the parser and the server stay in their documents.

## 1. Goal and limits of the first version

The app opens a CS2 match and shows a 2D replay: the map radar, player dots, grenades, the bomb, kills, the round timeline and a statistics table. **The owner's decision of 2026-11-13 (see sec. 8a): no online parsing through the server.** The JSON comes only from local parsing on the device (`LocalParser`, through `ios-bridge`, when the bridge is ready); until it is ready, the app works on JSON files bundled by hand (`Resources/SampleMatches/`). The app draws from ready JSON and does not see raw ticks.

The first version includes:

- a list of matches, a match summary, a list of rounds;
- a table of players for the match and for a round (kills, deaths, assists, damage, ADR, KAST, headshot percentage);
- a round replay: positions and view angles, hp, weapons, grenades (trajectories, smoke and fire areas), the bomb (including a dropped one), kills, damage, blinds, the round economy;
- local parsing of a demo on the iPad (offline) through `ios-bridge`.

It does not include: filtering by one player, heat maps, line-ups, comparing rounds, exporting clips, user accounts (there is one token), versions for iPhone and Mac (the interface does not forbid them, but they are not checked), distribution through the App Store (we install from Xcode on our own iPad).

## 2. Rule: the parser and the server are not changed

Work on the app does not change `parser-core/`, `server/`, `samples/`, `docs/format.md` and `docs/measurements.md` without the owner's confirmation. If the app needs something from them (a new JSON field, a cancel hook, a server fix), I first describe what to change and why, and wait for a "yes". There is one default exception: the new crate `ios-bridge/` and its entry in the workspace `Cargo.toml`; the root `Cargo.toml` is a shared file, adding a workspace member is allowed. Before a commit I check that `git diff --stat main -- parser-core server samples docs/format.md docs/measurements.md` is empty. Measurements on the iPad are written to `docs/measurements.md` only with the owner's permission (as it was for the server).

## 3. Stack and requirements

- Swift 5.9 or newer, SwiftUI, `@Observable`, Codable, `URLSession`, async/await, MVVM. Drawing: `Canvas` and `TimelineView`.
- The minimum is iPadOS 17 (the decision from `docs/archive/plan.md`). Build: Xcode 16.2, macOS Sonoma 14.5 or newer.
- Test device: iPad 7 (A10 Fusion, 3 GB of memory, iPadOS 18 at most). It is weak, which is good for checking: if it works there, it works everywhere.
- Third-party Swift packages are not needed in the first version.
- Installing on one's own iPad from Xcode with a free profile: the signature lives 7 days, then a reinstall is needed. With a paid Apple Developer account it is 1 year. The decision is the owner's and does not affect the architecture.

## 4. Structure

```
ios-app/                       Xcode project
  App/CS2AnalyzerApp.swift
  Models/                      Codable, one to one with docs/format.md
  Domain/                      MatchSource (protocol), RadarProjection, ReplayClock
  Sources/LocalParser.swift    ios-bridge (stage I9, postponed, sec. 8a)
  Storage/MatchStore.swift     local cache of parsed matches (stage I6, postponed)
  ViewModels/                  MatchList, MatchDetail, Replay, Settings
  Views/MatchList, MatchDetail, Replay, Settings, Components
  Resources/Maps/              radars and calibration
  Tests/
ios-bridge/                    Rust crate, C interface (stage I8, postponed)
```

Without online parsing (sec. 8a) `Networking/` and the server's `TokenStore.swift` from the original plan are not needed: there is one source, and `MatchSource` stays a protocol for the sake of clean layers (now one implementation, the bundled JSON files, then `LocalParser`) and not for a choice between the server and the device.

Navigation: `NavigationSplitView`. Matches and rounds on the left, the summary or the replay on the right. The data source is hidden behind the `MatchSource` protocol with the methods "parse a file" (returns a local JSON URL and progress) and "get the list/data". The rest of the code knows nothing about the source.

## 5. Models and decoding

The Codable structures repeat `docs/format.md`: the top level (`schemaVersion`, `map`, `tickRate`, `players`, `weapons`, `rounds`, `stats`), a round (`ticks`, `teams`, `tracks`, `events`, `bomb`, `grenades`, `summary`). The event tuples (`kills`, `damage`, `blinds`, `carrier`, `drops`, `pickups`, `inventory`, `weapon`) come as arrays: they are decoded through `unkeyedContainer` into named structures. The arrays `x, y, z, yaw, pitch, hp, money` stay `[Int32]`/`[Int16]` without wrappers, to draw by a snapshot index without going through objects.

Rules:

- `schemaVersion` is checked first. If the version is higher than the supported one, we show a clear error "update the app" and do not crash while parsing.
- Unknown fields are ignored (this way the format can be extended without breakage).
- Units: coordinates and angles are in tenths, they are converted to points/degrees in one place (`RadarProjection`, `ReplayClock`) and not all over the code.
- The decoding tests take the reference `samples/test_demo.expected.json.gz` (by a link from the project, no copying) and compare the number of rounds, players, sums in `stats` and several events by hand.
- The speed of decoding 19 MB of JSON (a full match) on iPad 7 is unknown: `JSONDecoder` creates many temporary objects. Measure in stage I1; if it takes longer than several seconds or noticeably more memory than 2x the size, decode rounds one by one (lazy reading with an index of rounds) or write the parsing by hand.
- Memory: we keep the JSON on disk, and in memory only the open round and the summary. The other rounds are decoded when selected.

## 6. Radar and coordinate conversion

Game coordinates are converted to radar pixels by the map calibration: `px = (x - pos_x) / scale`, `py = (pos_y - y) / scale` (the values `pos_x`, `pos_y`, `scale` are in the game's `overviews/<map>.txt`; the JSON coordinates are in tenths, so divide by 10). For every map there is a calibration file (`<map>.json`: image, `posX`, `posY`, `scale`) and a radar PNG.

- Maps for checking: `de_mirage` (the short demo) and `de_ancient` (the full match). The others are added the same way; 16 more maps have a calibration since N11 (sources and known limits: `Resources/Maps/README.md`).
- Maps with several levels (for example, Nuke and Vertigo) have a second radar and a height threshold `z`. They are not done in the first version; the app shows a warning if there is no calibration for a map. The calibration structure has a `levels` field from the start, so as not to break the format later.
- A question to the owner before stage I3: where to take the radar images. They come from the game files (Valve copyright); for personal use they can be taken from the installed game, but should not go into a public repository. I suggest putting only the calibration into the repository and adding the images to `Resources/Maps/` by hand (in `.gitignore`), with instructions on where to copy them from. The tests must not depend on the images.

## 7. Round replay

- The replay clock (`ReplayClock`): the current position is a game tick, not an index. Playback runs in real time (`TimelineView`/`CADisplayLink`), the speed is 0.25x, 0.5x, 1x, 2x, 4x. The snapshot index = `(tick - ticks[0]) / 4`, the frame is taken by the nearest one not later than the tick.
- Timeline: a slider over the round ticks, marks for kills, the bomb plant/defuse, the end of the freeze time. Jumping by a click on an event.
- What is drawn: players (colour by `teams[p]` in this round, teams swap at half-time), the view direction (yaw), dead players grey or hidden, the name and hp next to them; grenades by `ticks/x/y/z` (the flight point and the trace), smoke and fire areas by `area` with a start and an end; the bomb by `trackX/Y/Z` before the plant and by `bomb.x/y` after it; kills as a killer-victim line and in the feed; blinds.
- Data quirks the app must take into account: the last kill of a round comes at the `round_end` tick and is not visible in `hp`, so deaths are drawn by `events.kills` and not only by `hp == 0`; the bomb can be planted after `endTick`; a player without tick data counts as dead; yaw is in tenths of a degree.
- Layers and team panels (stage N7, `docs/archive/next-plan.md`): around the radar there are CT and T panels (at the sides in the wide layout, as strips above and below in portrait) with player cards of a fixed size (the size depends neither on the inventory nor on whether the player is alive; empty rows stay empty): the name with the number 1-5 in the team and health (a bar and a number), kills and deaths of the match by the current tick (`K 3  D 1`; the rules of `stats.rs`: any death, a kill only of an enemy), what is in the hands, the inventory (the main weapon or the pistol, grenades as coloured circles, armour with or without a helmet, the defuse kit), the bomb. For a dead player the inventory rows are empty, the score stays. On the radar the player number is drawn in the circle itself (visible also with the labels layer off), the plate at the dot carries the name. The "Layers" button in the toolbar: switches for the panels, labels, grenades, the bomb, kill lines and "Highlight team" (all/CT/T): the team not chosen is not hidden but dimmed until it is almost transparent (`RadarLayers.dimmedOpacity` = 0.18), so the circles, labels, grenades, kill lines and panels stay visible; a switched off layer removes its layer completely. The state is stored in `UserDefaults` (`RadarLayersStore`). The logic is moved out of the `View` into pure parts: `RadarLayers` (opacity by layers and the filter), `RoundSnapshot`, `InventoryItemKind`, `KillTally`, `TeamPanelBuilder`. After a match is selected, the side list is hidden and does not open by itself when the screen rotates (`RootView`: `.detailOnly` after the selection and again at every change of the window size); the list can be opened with the button in the navigation bar. There are no side captions above the panels ("Terrorists"/"Counter-Terrorists", by the owner's decision: the format has no team names, and the caption took space); the side is visible by the colour of the cards and numbers, for VoiceOver the panel has an invisible label. The row "Tick N / M" is removed from the controls (the speed switch takes the freed space). The title of the replay screen ("Replay: round N") is removed to free space for the radar (the round is visible in the "back" button). The kill feed sticks to the right edge of the whole radar area, that is, in portrait to the screen edge level with the cards, in landscape to the edge of the T cards (and not to the edge of the radar square as before, which left empty space on the left and right). Focus on a player and the card (N8) and the statistics screen (N9) are the next stages.
- Weapon names in events (`ak47`) and in the inventory (`AK-47`) are different entries of the `weapons` dictionary: comparing ids directly does not work. A matching table inside the app is needed (`WeaponNames`), it also gives the icon.
- Smoothness: 16 data frames a second. If it is jerky, we add linear interpolation of the position and angles between neighbouring snapshots (the angle crosses 360 by the shortest way). First check by eye on the device, do not do it in advance.
- `Canvas` performance: 10 players and up to several dozen grenades in a frame; the goal is 60 fps on iPad 7. Heavy things (the radar, static labels) are drawn once as an image.

**Drawing over the replay (plan III, `docs/archive/drawing-plan.md`).** Over the radar and the cards there is a layer `DrawingOverlay`; the logic is in `DrawingBoard`. The drawing is stored as fractions of the width of the region where it was started, lives until the round screen is left and is not written to disk. The controls strip is excluded from the drawing area.

**Map and round screens, loading (plan IV, `docs/archive/interface-plan.md`).** The players are in two team tables (`Domain/Scoreboard.swift`, `Views/ScoreboardView.swift`). The list of matches and a selected match are read in the background with a loading indicator (`MatchLibrary.load()`, `MatchOpener`).

## 8. Network (RemoteParser): not done, see sec. 8a

Below is the original plan of stage I5, kept for history and in case the decision changes. It is not implemented until the owner asks again.

It uses the API from `docs/server-doc.md`, sec. 5. The upload body is raw (`application/octet-stream`), the header `Authorization: Bearer <token>`, `X-File-Name` with the file name.

- Upload: `URLSession.uploadTask(with:fromFile:)` from a file and not from memory (a demo is up to 400+ MB). A background session (`URLSessionConfiguration.background`), so that the upload survives the app being minimized.
- Status: polling `GET /matches/{id}` once every 1-2 s (`stage`, `percent`, `error`). The statuses are `queued`, `parsing`, `done`, `failed`. The polling stops when the screen is left.
- Data: `GET /matches/{id}/data`, `URLSession` itself unpacks `Content-Encoding: gzip`. Downloading straight to a file (`downloadTask`), not to memory. `ETag` and `If-None-Match` for the cache (`304`).
- Server errors (JSON `{"error":{"code","message"}}`) are shown as clear text: 401 "wrong token", 413 "the file is over the server limit", 415, 422 "not a CS2 demo or it could not be parsed", 429 and 503 taking `Retry-After` into account, 507, 409 "not ready yet". An unavailable network and a timeout are told apart from server errors.
- Duplicate: `200` with the id of an existing match means "already uploaded", the app just opens it.
- Token and server address: the address is in the settings, the token is in the Keychain, not in `UserDefaults` and not in the logs. The address is only `https://` (except localhost for development: an ATS exception only for a debug build).
- Deletion: `DELETE /matches/{id}` with a confirmation; the local cache is deleted together with it.

## 8a. Owner's decision: no online parsing (2026-11-13)

Stage I5 (network, `RemoteParser`) was implemented (`APIClient`, `ServerModels`, `ServerError`, `TokenStore`, `ServerSettings`, a settings screen for the address/token, 15 unit tests, checked by hand against a local server, PR No. 25) and then rejected by the owner as a whole, before the merge. The decision:

- The app does no online parsing through the server. The only source of JSON is local parsing on the device through `ios-bridge` (`LocalParser`).
- `server/` (the crate and all its logic) is not deleted from the repository: it may be needed later if the decision changes. It is just no longer used by the app, and the network code in the app (`Networking/`, `Storage/TokenStore.swift`, `Storage/ServerSettings.swift`, `Views/SettingsView.swift`) is not written again until the owner asks.
- `ios-bridge` (stage I8 below) is a large separate piece of work (a Rust `staticlib`, a C interface, an iOS build, the risk with `demoparser2`); it has not been started separately yet. Until it exists, the development of the app goes on with JSON files bundled by hand (`Resources/SampleMatches/`, as in I2-I4) and not with I8/I9/I6 (the storage was designed for a server cache with `ETag`; for local parsing it makes sense to rethink it when its turn comes).
- The next active stage is I7 (polishing): it needs neither the network nor the bridge, it is pure work on the interface and the quality of the app itself.
- Sections 8, 9, 10, 11 below describe the original plan (network, storage with a server cache, the bridge, source settings); read them with this decision in mind: the ideas of local parsing and local storage are relevant, everything about the server/source/offline fallback is not.

## 9. Local storage (MatchStore)

Without online parsing (sec. 8a) the `id` is always local (the SHA-256 of the demo, one file is not parsed twice), `etag`/reloading from the server is not needed.

**The storage mechanics were made in I9** (`Storage/MatchStore.swift`): a directory in `Application Support`: `matches/<id>/{match.json.gz, meta.json}`; `id` is the SHA-256 of the demo, computed as a stream (`DemoHasher`, `Storage/DemoFileAccess.swift`), the file is not read into memory whole. The JSON is stored compressed (as decided in this section below); `meta.json` carries a summary (map, score, number of rounds/players, `schemaVersion`, time of parsing and of the last opening, size), so that the list of matches does not need to unpack each one. The match directory is excluded from iCloud backups (`isExcludedFromBackup`). If the cache already has a match with this `id` and the same `schemaVersion`, the parsing is skipped and only `lastOpenedAt` is updated.

**Size control was made in I6** (`MatchStore.enforceSizeLimit(maxBytes:)`, `MatchStore.totalSizeBytes`): it deletes the oldest matches by `lastOpenedAt` until the total cache size fits into the limit (the setting `AppSettings.maxCacheBytes`, 1 GB by default, `UserDefaults`). It is called after every import (`MatchLibrary.importDemo`) and at once when the limit is changed in `SettingsView` (`MatchLibrary.enforceCacheLimit()`). Manual deletion is `MatchStore.delete(id:)` / `MatchLibrary.deleteCached(id:)`, available in `SettingsView` (a swipe in the list of cached matches) and with the "Clear cache" button (deletes all at once).

- Whether to store the JSON compressed: compression saves space (19.2 MB against 3.3 MB) but needs unpacking on opening (`Compression`, `zlib` after removing the gzip header). The decision by the decoding time (I1 showed it to be fast on both devices, see `docs/summary.md`): opening stays fast, so **it was decided to store it compressed**.
- If the `schemaVersion` in the cache is lower than the current one (a new version of `ios-bridge`/the parser), the entry is marked outdated: the source demo is parsed locally again (if it is still available by a security-scoped URL) or the user gets an explicit warning.
- The app does not copy or store the source `.dem` files. For local parsing the file is opened by a security-scoped URL from Files (`withDemoFileAccess`, `Storage/DemoFileAccess.swift`); `NSFileCoordinator` itself waits for the download if the file is in iCloud Drive.

## 10. Local parsing: `ios-bridge` and `LocalParser`

**Stage I8 (the bridge) is done.** `ios-bridge/` is a new Rust crate (`crate-type = ["staticlib", "rlib"]`), its only dependency is `parser-core` (as a library, unchanged) plus `flate2` for `.json.gz`. Without Tokio, Axum and the network.

The C interface (implemented, `ios-bridge/src/lib.rs`):

- `int32_t cs2_parse_file(const char *path, const char *out_path, Cs2ProgressCallback progress_cb, void *user_data, const Cs2CancelToken *cancel)` parses a demo and writes gzip-compressed JSON to `out_path` (overwrites the file if it exists); 0 means success, otherwise an error code (`Cs2Status`: 1, wrong argument/path; 2, input/output error; 3, parsing error; 4, a panic crossed the C boundary, a reserve in case the inner protection fails; 5, the parsing was cancelled through the token: no output file is created, an existing file at `out_path` is not touched). Cancelling (stage N3): `Cs2CancelToken *cs2_cancel_token_new(void)`, `void cs2_cancel_token_cancel(const Cs2CancelToken *)` (from any thread, repeatedly, `NULL` is safe), `void cs2_cancel_token_free(Cs2CancelToken *)` (`NULL` is safe; a double free and freeing during a running parsing are undefined behaviour, the token must outlive the call); `cancel == NULL` means parsing without cancelling. The token goes from `cs2_parse_file` further to `parser-core` (`CancelToken`), it is checked at every demo frame.
- `char *cs2_last_error(void)` is the text of the last error of this thread (a Rust string, it is taken once: a repeated call without a new error returns `NULL`), `void cs2_string_free(char *s)` frees it.
- Progress: `typedef void (*Cs2ProgressCallback)(uint32_t stage, uint32_t percent, void *user_data)`, the stages as in `parser_core::Stage` (0 Events, 1 Players, 2 Grenades, 3 Assemble, 4 Done). **Stage I9 is done:** in Swift it is `LocalParser.parse` (`Domain/LocalParser.swift`), a synchronous wrapper which itself wraps the callback into an `Unmanaged` pointer (not an `AsyncStream` as planned: an ordinary `@escaping` callback turned out simpler and no different in essence; the callback is called from a background thread anyway, and `ImportCoordinator` itself moves it to `@MainActor`).
- The result is written to a file and not returned as a string, so that the JSON does not live in memory in Rust and Swift at the same time. The caller (`MatchLibrary.importDemo`, I9) calls `LocalParser.parse` from `Task.detached(priority: .userInitiated)`, not from the main thread; the function itself is synchronous and knows nothing about threads.
- Panics do not cross the C boundary: `parser-core` already catches them with `catch_unwind`, `cs2_parse_file` wraps the whole call in one more `catch_unwind` (in case of a panic in the bridge itself, for example, a wrong path). Building with `panic = "abort"` is forbidden everywhere in the dependencies of this crate (otherwise `catch_unwind` does not work); this workspace has the default profile (unwind), nothing had to be changed.
- Cancelling (stages N1-N4, `docs/archive/next-plan.md`): demoparser2 is vendored in `third_party/demoparser` and checks the cancel flag at every demo frame (N1b, N2), `ios-bridge` gives the token (N3), the app (N4): `ParseCancellation` (a wrapper over `Cs2CancelToken`, a new one for every parsing), `LocalParser.parse(..., cancellation:)` throws `LocalParserError.cancelled`, `MatchLibrary.importDemo(at:cancellation:onProgress:)` checks the token while hashing and before writing to the cache (after cancelling nothing appears in `MatchStore` or in the list, the temporary file is deleted), `ImportCoordinator` got a `.cancelling` state and `cancel()` (cancelling is not an error: the state goes back to `.idle`, nothing is written to `ErrorLog`; late progress does not change the state). The `ImportProgressView` screen: a "Cancel" button ("Cancelling…" during the cancellation); the sheet cannot be swiped away while parsing or cancelling is in progress (`interactiveDismissDisabled`), it can be closed only with the button. A change from the original idea of N4: "cancelling when the sheet is closed" is replaced with a ban on closing and an explicit button, so that the sheet does not flicker during the cancellation. If the parsing finished before it saw the cancellation and the result is already written to the cache, it is delivered as an ordinary success.

Tests (`ios-bridge/tests/ffi.rs`, `cargo test -p ios-bridge`): a full parsing of `samples/test_demo.dem` through `cs2_parse_file` with a check that the progress callback is called and the result equals `parser_core::write_json` byte by byte (skipped without the demo, as in `parser-core`); a missing path and a `NULL` path return the expected error code and a non-empty `cs2_last_error`, without a panic. They build and pass on the host (the FFI does not depend on the architecture); cross-compilation for iOS is checked separately, by a build and not by a test (the `demoparser2` core cannot run outside a demoparser2 parsing on the host without a real demo on the device anyway).

Build (`ios-bridge/build-xcframework.sh`, checked):

- Targets: `aarch64-apple-ios` (device) and `aarch64-apple-ios-sim` (simulator on Apple Silicon); `x86_64-apple-ios` was not needed (the Intel simulator is not used). `cargo build --release` for both targets, the header is generated by `cbindgen` (`ios-bridge/cbindgen.toml`), then `xcodebuild -create-xcframework` packs both `.a` files with a common header into `ios-bridge/build/IosBridge.xcframework` (the directory is not in git, it is built by the script).
- Risk No. 1 (building `demoparser2` for iOS) **was not confirmed**: `cargo build -p parser-core`/`-p ios-bridge` for both targets (debug and release) passes without a single change, neither in `parser-core` nor in the dependencies. Tested on the demoparser2 commit pinned in `Cargo.toml` (the same one checked by the server and the parser examples).
- Risk No. 2 (the size of the `.a`) did not become a problem at the stage of building the library. **I9:** the `.xcframework` is included in the app through a Run Script build phase (`ios-bridge/build-xcframework.sh` is called before `Sources`, always; the dependency is not tracked by modification time, a rebuild is fast thanks to the cargo cache) and `PBXFrameworksBuildPhase` (linking a static library, without Embed, there is nothing to copy); the header + `module.modulemap` from the `.xcframework` give `import IosBridge` in Swift directly, without a bridging header. Checked by a build for the simulator and a real device (`xcodebuild build`): it links and builds on both.
- The check "a call from a small program on the simulator" (`ios-bridge/smoketest/`): a C program (`main.c`) is built with `clang` for `iphonesimulator`, linked against the simulator slice of the `.xcframework` and run through `xcrun simctl spawn`, so it really runs in the simulator runtime and is not only compiled for it (it is a separate check from `cargo test`, which runs the FFI on the host). Calling `cs2_parse_file` on `samples/test_demo.dem` in the simulator gave JSON equal to `samples/test_demo.expected.json.gz` byte by byte. Script: `ios-bridge/smoketest/run-on-simulator.sh [<simulator>]`.
- Memory and time on the device (footprint, the 40-55 s estimate) were not measured, this is stage I10 (measurements on iPad 7).
- Choosing a file: **done** (`fileImporter` with `UTType(filenameExtension: "dem")`, `withDemoFileAccess` with `startAccessingSecurityScopedResource` + `NSFileCoordinator` for iCloud Drive). The "+" button in the toolbar of the match list (`MatchListView`) opens the system picker; it was checked that it really opens and filters by `.dem` (a screenshot on the simulator); choosing a file through the Files picker and watching the progress to the end is in the owner's manual checklist (like screen rotation in I7): interaction with the system Files picker was not automated through XCUITest, because it is fragile and carries no risk that is not already covered by the tests below.

## 11. Settings

Without online parsing (sec. 8a) there is no source choice, parsing is only on the device, and the section becomes simpler. **Done in I6** (`Views/SettingsView.swift`, opened with the gear in the toolbar of the match list):

- The maximum cache size (a `Picker` with options from 256 MB to 4 GB, `AppSettings.maxCacheBytes`) and the space used now; clearing the cache (the "Clear cache" button deletes all the cached matches) and manual deletion one by one (a swipe in the list of cached matches; the bundled samples `sample-mirage`/`sample-ancient` are not shown in this list, they cannot be deleted, and they have no entry in `MatchStore`).
- Cached matches open without a network (the app is always offline anyway), there is no need to show it separately.
- Diagnostics: the app version (`CFBundleShortVersionString`/`CFBundleVersion`), `schemaVersion` (`supportedSchemaVersion`), the `ios-bridge` version (a new C function `cs2_bridge_version()`, a static `'static` string from `CARGO_PKG_VERSION`, unlike `cs2_last_error` it does not have to be freed), a "copy error log" button (`ErrorLog`, up to the last 50 entries in `Application Support/error-log.json`; file system paths in the messages are removed with a regular expression before writing, in case `NSFileCoordinator`/`NSError` puts the path to the user's demo into the text).

## 12. Testing

- Unit tests (XCTest, without a device): decoding the reference, `RadarProjection` (known map points to known pixels), `ReplayClock` (snapshot index by tick, round bounds, changing the speed), `WeaponNames`, `MatchStore` (cache, size limit, `MatchStoreTests`), `AppSettings`/`ErrorLog` (`AppSettingsTests`/`ErrorLogTests`, stage I6).
- Interface snapshots (optional): rendering one `Canvas` frame to an image and comparing; not mandatory in the first version.
- Device: on iPad 7 the time and memory are measured (`LocalParserPerformanceTests`, stage I10, `docs/measurements.md` section "iPad 7" instead of Instruments; measurements through `mach_task_basic_info`/`CFAbsoluteTimeGetCurrent` right from the test turned out to be enough). Screen rotation, background/lock, lack of memory (jetsam) are not checked, see "What is left" in `docs/summary.md`.
- The test data must not require a `.dem` in git: the full match and the short demo are taken from `samples/` on the developer's machine (on the simulator directly; on a real device copied to the app's `Documents` with `xcrun devicectl`, see `docs/summary.md`).

## 13. Risks

- Building `demoparser2` for iOS (sec. 10): it may not build or may need changes; checked first.
- Memory and time of parsing on iPad 7 (sec. 10): local parsing of a full match may be impossible there; without the server (sec. 8a) it means that such matches cannot be opened at all for now; the owner is warned.
- Speed and memory of `JSONDecoder` on 19 MB (sec. 5).
- Smoothness of 16 frames a second and angular grenade trajectories (sec. 7).
- Radars: images and a calibration of every map are needed, multi-level maps are not in the first version.
- The demo format and the JSON change: `schemaVersion` is checked.
- Copyright of the radars and weapon icons: do not publish in the repository without the owner's decision.
- Signing and installation: the lifetime of a free profile (sec. 3).

## 14. Development stages

Every stage is a separate branch and a PR; `docs/summary.md` is updated before a push; push and PR only after the owner's "yes". The app is first made on ready JSON, without the server and the bridge. The numbering of the project plan (I1-I10) below is the original one, from `docs/archive/plan.md`, sec. 7; the status of every stage after the decision of sec. 8a is given separately.

- I0. Preparation. An Xcode project in `ios-app/` (iPadOS 17, iPad), `.gitignore` for `xcuserdata`/`DerivedData`, an empty `NavigationSplitView`, a run on the simulator and on iPad 7. Check: the app starts on the device. **Done.**
- I1. Models and decoding. Codable by `docs/format.md`, a `schemaVersion` check, tests on the reference, measuring the time and memory of decoding the full JSON on the simulator and the device (get the JSON of the full match with the `parse` command from `CLAUDE.md`). Decisions: whether the cache is compressed, lazy reading of rounds. **Done.**
- I2. Match list and statistics. A list from local JSON files (bundled by hand for now), a match summary (map, score, rounds), a table of players from `stats`, rounds with the `summary`. **Done.**
- I3. Radar and projection. `RadarProjection`, calibration of `de_mirage` and `de_ancient`, showing a static map with the player dots of one snapshot. Decide the question of the radar images (sec. 6). **Done.**
- I4. Round replay. `ReplayClock`, `Canvas`, a slider, speed, kill events, grenades, the bomb, smoke and fire areas, blinds. The `WeaponNames` table. Checking smoothness on the device; a decision on interpolation. **Done.**
- I5. Network (`RemoteParser`). **Cancelled by the owner's decision (sec. 8a, 2026-11-13).** It was implemented and checked (PR No. 25) but rejected before the merge: the app does not use the network.
- I6. Storage and cache. `MatchStore`, an outdated schema, a size limit, deletion (without `ETag`, which was a part of the network plan, sec. 8a). **Done**: a size limit (`AppSettings.maxCacheBytes`, set in `SettingsView`), automatic deletion of old matches by `lastOpenedAt` when the limit is exceeded, manual deletion (a swipe and the "Clear cache" button). Also diagnostics (app/format/bridge versions, error log), sec. 11.
- I7. Polishing. Errors and empty states, indicators, weapon icons, accessibility (Dynamic Type, VoiceOver where applicable), screen rotation, dark theme. **Done** (PR No. 27).
- I8. The `ios-bridge` bridge. First a check that `parser-core` builds for `aarch64-apple-ios` and `aarch64-apple-ios-sim`; then the C interface, the header, the XCFramework script, a test of a call from a small program on the simulator. If the build is impossible without parser changes, stop and ask the owner. **Done**, see sec. 10 (risk No. 1 was not confirmed: `demoparser2` builds for both targets without changes).
- I9. Local parsing (`LocalParser`). Choosing a `.dem`, calling the bridge in the background, progress, writing to `MatchStore`, an error screen, a warning about cancelling. **Done**, except for a manual check of the Files picker itself on the device (see sec. 10); it is in the owner's checklist.
- I10. Measurements. Measuring the time and memory on iPad 7 (the short demo and a full match) after `ios-bridge` appears, writing the results to `docs/measurements.md` (with the owner's permission). There is no source switch and no offline fallback any more (sec. 8a, 11): there is one source, the device. Closes stage 10 of the parser (`docs/parser-doc.md`, sec. 7). **Done**: the short demo 4.1 s/~130 MB, the full match ~25 s/~750-850 MB, several times better than the previous estimate (40-55 s). Details are in `docs/measurements.md`, section "iPad 7".

Before the decision of sec. 8a the assumed order was: I5-I6 (network) do not depend on I3-I4 (replay), and I8 (checking the iOS build) is worth doing as early as possible because it is the largest risk. I5 is cancelled; I6-I10 are done. The whole plan I0-I10 (`docs/archive/plan.md` sec. 7) is closed.
