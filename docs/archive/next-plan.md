# Plan II: cancelling the parsing, cleanup, developing the replay

Written after plan I0-I10 was closed (`docs/ipad-doc.md`, sec. 14). The stage numbering is new (N1-N…) so as not to confuse it with the old plan. The owner's decisions of 2026-11-30 are recorded in sec. 1.

## 1. Owner's decisions

- Taken into work: cancelling the parsing (N1-N4), cleanup (N5-N6), developing the replay (N7-N8; N9 is cancelled). **Plan II is done**; N10 is postponed, N11 is mostly done (2026-12-19).
- Not taken and forgotten: fixes after manual checks as a separate item of the plan; the network and the server (I5 stays cancelled, `server/` lies in the repository unused, sec. 8a of `docs/ipad-doc.md`). If manual checks on iPad 7 find something, the owner will say so separately.
- **Postponed but remembered** (for the future): N10 "Timeline revision" (marks by event type, jump to the nearest kill, frame step, repeating a part of a round) and N11 "More maps" (done on 2026-12-19 for 16 more maps; the lower levels of Nuke, Train and Vertigo are left).
- **Permission to change `parser-core`:** the owner allowed changing `parser-core` for cancelling the parsing (N2-N3) and for removing `clippy` warnings (N6). Nothing else without a new confirmation. The limits stay: the JSON format does not change, the reference `output_matches_the_reference_json` matches byte by byte, `parser-core` has no Tokio, network or platform code; `docs/format.md`, `docs/measurements.md`, `samples/` and `server/` are not touched (the N4 measurements go to `docs/measurements.md` only with a separate permission).
- If N1 shows that the parsing cannot be interrupted inside a pass, we go back to discussing the options with the owner (we do not choose between "cancelling in seconds" and a demoparser2 fork ourselves).
- The branches `feature/ipad-i5` (closed PR No. 25) and `feature/server-*` are not deleted.

## 2. Process

One stage is one branch and one PR. `docs/summary.md` is updated before a push. Push, PR and merge only after the owner's "yes". Checks on the simulator and on iPad 7; `CS2AnalyzerUITests` only on the simulator, `CS2AnalyzerTests` may run on the device. Before a commit: `git diff --stat main -- parser-core samples docs/format.md docs/measurements.md` is empty, except for stages N2, N3 and N6, where changes of `parser-core` are expected (and only there).

## 3. Block A. Cancelling the parsing

**Initial state.** `parse` reads the demo in three demoparser2 passes: events and roster, player ticks, projectiles. Inside a pass the core has neither a hook nor a cancel flag; progress is reported only at step boundaries. If the import sheet is closed, the parsing in `Task.detached` still runs to the end and takes memory (about 850 MB on a full match, about 25 s on iPad 7).

- **N1. Research: where the parsing can be interrupted.** Find out whether demoparser2 (its version is pinned in the dependency) gives an interruption point inside a pass: a callback, an iterator over packets or an error from user code. Measure the length of each of the three passes on a full match. Result: a note with the options and an estimate of the cancelling granularity, a PR with the document only, no code is written.
  - Option 1: the cancel flag is checked between the passes and in the assembly loops (`extract`, `stats`); cancelling works in seconds.
  - Option 2: an interruption inside a pass (almost instant cancelling); may need a fork or a patch of demoparser2.
  - If only option 2 fits or a pass cannot be interrupted, stop and discuss with the owner.
- **N1b. Vendoring demoparser2.** By the owner's decision option B is implemented by vendoring and not by a fork: `parser` and `csgoproto` are in `third_party/demoparser/` (about 2.6 MB), `parser-core` uses them through `path`. No change of behaviour: the reference and all the tests pass, the `Dockerfile` (server only) is not touched. Done as a separate PR before N2.
- **N2. Cancelling in `parser-core`.** **Done** (see `docs/summary.md`, No. 33). `CancelToken` (`Arc<AtomicBool>`), `ParseError::Cancelled`, the token is optional, the public API does not break. Tests: cancelling before the start, between passes, calling again after cancelling; the output without cancelling matches the reference byte by byte. Full match: `cargo test --release -p parser-core --test full_match`.
- **N3. Cancelling in `ios-bridge`.** `cs2_cancel_token_new`, `cs2_cancel_token_cancel`, `cs2_cancel_token_free`; `cs2_parse_file` takes an optional token; a new code `Cs2Status::Cancelled` (5); the cbindgen header and the FFI tests are updated. When cancelled, no output file is created (and an existing one is not overwritten). **Done** (`docs/summary.md`, No. 34). A correction to the original wording: "a double free is safe" cannot be done in C, only `NULL` is safe; a double free is documented as undefined behaviour. Important: new C functions require clearing `ModuleCache.noindex` when building (see `docs/summary.md`).
- **N4. Cancelling in the app.** A "Cancel" button in `ImportProgressView`, cancelling when the sheet is closed. `LocalParser` gets the token, `ImportCoordinator` gets a `cancelling` state. A partial result does not get into `MatchStore`. Tests on the simulator, unit tests on the device, a measurement on iPad 7: cancelling delay and the memory peak after it. **Done** (`docs/summary.md`, No. 35). Difference: instead of "cancelling when the sheet is closed", the sheet cannot be swiped away during the parsing, it can be closed with the "Cancel" button (the sheet does not flicker while cancelling).

## 4. Block B. Cleanup

- **N5. Branch cleanup.** The list of remote branches fully merged into `main` (`git branch -r --merged origin/main`) is shown to the owner; only they are deleted, only after a "yes". `feature/ipad-i5` and `feature/server-*` stay. There is no way back without a local copy, so the list is confirmed beforehand.
- **N6. `clippy` warnings in `parser-core`.** **Done** (`docs/summary.md`, No. 36). Only changes without a change of behaviour; the reference stays byte-identical; the goal: `cargo clippy --workspace` without warnings in `parser-core`. Done after N3 to avoid conflicts.

## 5. Block C. Developing the replay

All the stages use the current JSON format, `parser-core` is not affected.

- **N7. Layers and filters on the radar.** **Done** (`docs/summary.md`, No. 37). Switches for grenades, the bomb, kill lines and labels; a team filter; the state is remembered in `UserDefaults`.
- **N7c. Timer and ammo in the app.** **Done** (`docs/summary.md`, No. 41, PR No. 41): the game timer badge at the top left of the radar, "magazine/reserve" ammo on the card; the reason for a wrong reserve was found and fixed (the `m_pReserveAmmo` array in the vendored parser); the replay resets when the screen is left, armour is next to K/D, no grenade trajectory lines.
- **N7b. Game clock and ammo in the format (data).** Added at the owner's request after N7: the player card needs the magazine and the reserve, the replay screen needs the real in-game timer (not inferred). The owner's permission of 2026-12-01 to change `parser-core`, `docs/format.md` and the reference `samples/test_demo.expected.json.gz` (only for this). **Done** in this branch (`docs/summary.md`, No. 38); the interface (the timer in the left corner of the radar area, ammo in the inventory row) is the next stage after N7 and N7b are merged.
- **N8. Player selection (changed by the owner on 2026-12-01).** Touching a player's card on the radar screen "selects" the player: the others are dimmed the same way as with the "one team" layer. Touching other cards extends the selection (several players can be selected, a dimmed one becomes selected). The "Clear selection" button is visible only while at least one player is selected and deselects everybody. There is nothing else in N8 (no card with money, no event filter, no selection by touching the radar). **Done** (`docs/summary.md`, No. 42); the frame of a selected card does not change (owner's decision), the selection is removed by touching the card again.
- ~~**N9. Statistics by rounds and players.**~~ Cancelled by the owner on 2026-12-01: not needed on this screen.

## 6. Order

The order was approved by the owner (2026-11-30): **N5, N1, N1b, N2, N3, N4, N6, N7, N8** (N9 is cancelled). Block A strictly in order; one PR at a time.

## 7. Unit tests (owner's requirement)

The owner's conditions: a test is deep enough and is not adjusted to a green result; when the logic changes, the test changes too; tests are isolated so that new logic does not break unrelated parts of the app. Every stage N2-N4 and N7-N8 brings its tests in the same PR. Below are the proposed rules; they come into force after the plan is confirmed.

**Rules for all tests**

1. **Check behaviour, not the implementation.** The expected value comes from an independent source: counted by hand on a small synthetic model, taken from the reference `samples/test_demo.expected.json.gz` or from the specification (`docs/format.md`). It is forbidden to expect what the test itself computed with the same function, and to weaken a check so that the test passes.
2. **Checking that a test is alive.** For every new piece of logic the PR describes one or two mutants (for example, "remove the flag check", "`<` instead of `<=`"), and the test must fail on them. It is checked by hand before the PR, the result is written in the PR description. A test that passes on broken logic is considered defective.
3. **Boundary and negative cases are mandatory:** an empty round, a player without tick data, a dead player, no kills, cancelling before the start and at the end, a zero limit, a repeated call, `null` in the C interface.
4. **A change of logic changes the test.** If a PR changes behaviour, the description lists the changed tests and the reason; tests are not removed or relaxed silently. Fixing a bug starts with a test that fails on the old code.
5. **Isolation.** Every test creates its own environment: a temporary directory for `MatchStore`, `UserDefaults(suiteName:)` with a random name, its own `ErrorLog`; there is no shared global state and no dependence on the order of running. External dependencies (parser, clock, file system, cancel token) are injected through parameters or protocols, so the screen logic can be checked without the bridge and without a demo. Tests of one component do not import fixtures of another: `parser-core` knows nothing about `ios-bridge`, the logic of layers and focus knows nothing about parsing and the cache.
6. **Layers of checking.** Logic that can be moved out of a `View` lives in pure structures and models (`RadarLayers`, `FocusState`, `StatsTable`) and is checked by unit tests. SwiftUI code is checked by minimal UI tests only on the simulator; on a real iPad 7 only `CS2AnalyzerTests` are run.
7. **Two kinds of data:** a small synthetic model built in the test by hand (fast, the expected values are counted by hand), and a real demo from `samples/` as an integration check; without the demo such tests are skipped, as now.

**What exactly is tested by stages**

- **N2 (`parser-core`):** a cancel token set before the start gives `Cancelled` without output; cancelling from another thread in the middle of the parsing interrupts it (without guessing with `sleep`: the token is set in the progress callback at a particular step); cancelling and success do not affect each other on repeated use; without a token the output equals the reference byte by byte.
- **N3 (`ios-bridge`):** the token life cycle (create, cancel, free; a double free and `null` are safe), the status `Cancelled` instead of a parsing error, no temporary file is left, an ordinary call without a token works as before (regression).
- **N4 (app):** the `ImportCoordinator` state machine (`idle`, `parsing`, `cancelling`, `failed`) is checked on a replacement parser through a protocol; cancelling does not write to `MatchStore` and does not write an error to `ErrorLog`; importing again after cancelling works; closing the sheet cancels exactly once.
- **N6 (`clippy`):** no new tests, but the reference and all the `parser-core` tests pass without changes (the proof that the behaviour did not change).
- **N7 (layers):** which layers are on after a set of switches, the team filter, saving to and reading from an isolated `UserDefaults`, default values and a corrupted saved value.
- **N8 (player selection):** selecting, adding the second and further players, touching a selected one again (deselects one or not, as decided during the development), clearing all; dimming of the unselected with a non-empty selection and no dimming with an empty one; selecting a dead player; the selection is cleared when the round changes.

## 8. Reference of the radar and statistics interface

Reference: a screenshot of a Dust2 broadcast given by the owner (2026-11-30). We take the layout and the style, not the content.

**Taken**
- The radar in the centre, team panels (CT and T) on the left and right with the team colour code (blue and orange); the map name in large type at the top left.
- The team name (text) above the list of players.
- Five player rows in a panel: the slot number (1-5) and the name; the same number is drawn next to the player's dot on the radar, so that a row can be matched with a dot.
- A label at the player's dot on the radar (a plate in the team colour, the name).
- Bomb site markers (A and B) in red on the radar.
- A dotted/solid line of movement and weapon icons at the labels (the AWP, for example, has an icon).

**Changed at the owner's request**
- Instead of the player's position name (the role, "Flex Rifler", "IGL" and so on) we show the **inventory and health**: a bar or a number for hp, the current weapon, equipment (armour and helmet, grenades, the bomb, the defuse kit). Source: the `hp` arrays and the inventory from the format, names and icons through `WeaponNames`.

**Not added (crossed out in the reference)**
- The tournament logo and name, the organizer's logo, captions about the statistics period ("last months"), the "recent form" block (W/L), win percentages and series scores, the viewer counter. Player photos are not needed either: there is no data for them.

**Images.** Team logos and photos are not added to the app. If the interface needs any generated image (icons, backgrounds, plates), I will first ask for your consent: what exactly and why. For now we plan to get by with system SF Symbols and SwiftUI drawing.

**How this maps to the stages.** N7 gives the layers and the frame of the layout (team panels, labels at the dots, switches). N8 gives player selection by touching cards. N9 (a statistics screen) is cancelled.
