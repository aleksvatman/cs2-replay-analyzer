# Plan V: possible improvements

Written 2026-12-20, after plans I-IV were finished and the server was removed. **Nothing here is started**: it is a list by priority, every stage is separate, and the owner chooses which ones to take. All the items come from reading the current code.

Size: S is a few edits, M is one PR, L is several PRs or research. "Parser" means that a separate permission of the owner to change `parser-core` is needed.

**Not proposed**, because the owner has already declined it: a server and the network, grenade trajectory lines, statistics on the replay screen (N9), a change of the score.

## Block A. Accuracy and reliability (start here)

| No. | What is wrong now | What to do | Size |
|---|---|---|---|
| A1 | Smoke and fire have a fixed size on the screen (36 and 22 points), whatever the map and the size of the radar. By a rough calculation smoke is about twice too large on Mirage and almost three times on Nuke | Compute the radius in game units through `RadarCalibration.scale`. The radius of smoke in the game is about 144 units, to be checked on a demo. `Views/ReplayView.swift`, `drawGrenades` | S |
| A2 | Matches parsed before the timer and ammo appeared do not get them even when imported again: the cache compares only `schemaVersion`, which was not raised then | Keep a parsing version in `CachedMatchMeta`; parse an old entry anew when it is imported again. `Storage/MatchStore.swift`, `ViewModels/MatchLibrary.swift` | S |
| A3 | Opened matches stay in memory (`openedMatches`) until the list is refreshed, and so do both samples. A risk on iPad 7 with 3 GB | Keep only the current match. Measure the memory before and after | S |
| A4 | `MatchDetailView` has `.id(match.map)`. With two matches on one map a round of the previous match may stay open. This is a suspicion, not a confirmed defect | First a test that reproduces it, then `.id` by the match identifier | S |
| A5 | During parsing the screen may go dark, and the system may stop the app when it is minimized | Keep the screen on during an import; show a clear message after an interruption. `ViewModels/ImportCoordinator.swift` | S |
| A6 | The parser is checked on two demos, Mirage and Ancient | Collect 5-6 demos: Nuke, Dust 2, Inferno, overtime, pauses, a match with a bot or a player who left. Run the common checks of `parser-core/tests/common`. The files are needed from the owner | M, then by the result |

## Block B. Everyday convenience

| No. | What | Size |
|---|---|---|
| B1 | **Match list.** It shows only the map, the score and the numbers of rounds and players, so two matches on one map cannot be told apart. Add the date of parsing (already in `CachedMatchMeta.parsedAt`), the file name, the user's own name for a match, sorting and search | M |
| B2 | **Moving between rounds from the replay:** previous and next, automatically if wanted. Now one has to go back to the list | S-M |
| B3 | **Timeline** (the postponed N10): marks of different types, a jump to the previous or next kill, a frame step, repeating a fragment | M |
| B4 | **A faster list at launch.** On iPad 7 it is ready after 6 s, because two samples are read in full every time. Bundle their summaries and read the match itself when it is opened. `MatchLibrary.loadSamples` | S |
| B5 | **Kill feed:** show wallbangs, kills through smoke and no-scopes. The data is already in `Kill.flags`, only the headshot is shown | S |
| B6 | **Opening a `.dem` from Files** through Share or Open in; importing several files in a queue | M |
| B7 | **A picture of a moment:** save or send the radar together with the drawing | S-M |
| B8 | **Bookmarks:** mark a tick, add a short caption, return to it from a list. The drawing can be kept with the bookmark | M |

## Block C. Analysis

| No. | What | Size |
|---|---|---|
| C1 | **Team names.** The core can read `m_szClanTeamname`, so "Started as T" can become "NAVI". The JSON format has to be extended; matches without names keep the side | M, parser |
| C2 | **Lower levels of Nuke, Train and Vertigo.** The height limits are known, the calibration already has the field `levels`, and the data has `z`. Three pictures are needed from the owner | M |
| C3 | **Round economy:** money, the cost and the type of the buy in the list of rounds. `money` and `spent` are already in the data | M |
| C4 | **Use of grenades:** how many enemies were blinded and for how long, grenade damage. `enemiesBlinded` is already counted but not shown anywhere | S-M |
| C5 | **A heat map and a map of deaths** of a player or a team over the match | M |
| C6 | **A player across matches:** average numbers by `steamId` over the parsed matches | L |

## Block D. Performance (measure first, then change)

| No. | What | Size |
|---|---|---|
| D1 | **Replay screen.** The timer runs 30 times a second even on pause, and the radar image is loaded from the disk inside `body`. Measure the frames and the load on iPad 7; if it is confirmed, load the image once, stop the timer on pause and tie the movement to a fractional tick instead of a whole one | S-M |
| D2 | **Faster parsing.** The file is read three times (2.7 + 3.8 + 2.5 s on a Mac). Research joining the passes of players and grenades. It may save up to a quarter of the time; this is an estimate, not a measurement | L, parser |

## Block E. Repository and code

| No. | What | Size |
|---|---|---|
| E1 | CI in GitHub Actions: Rust tests, `clippy`, a build of the app and its unit tests. The tests on large demos will be skipped | M |
| E2 | Remove the old copies of matches in `CS2AnalyzerTests/Resources` (4.2 MB) and move the tests to the bundled samples | S |
| E3 | Split `ReplayView.swift` (741 lines) into the radar, the controls, the kill feed and the legend without a change of behaviour. Better done before B2-B3 | M |
| E4 | Formatting of `parser-core` and `ios-bridge`; deleting the merged branches | S, parser |
| E5 | An app icon and a licence file. The owner's decisions are needed | S |

## Recommended order

1. **First wave:** A1-A5, B1, B4, B5. Small changes with a visible result, the parser does not change.
2. **Second wave:** E1, E2, E3, then B2 and B3. First protection from mistakes and splitting the large file, then new functions of the replay.
3. **Third wave:** A6 and C2, when there are demos and pictures; C1 after the permission to change the parser.
4. **If wanted:** B6-B8, C3-C6, D2, E4, E5. D1 moves up if the replay on iPad 7 is noticeably jerky or heats the device.

## Needed from the owner

- Demos on other maps and one with overtime (A6).
- Pictures of the lower levels of Nuke, Train and Vertigo (C2).
- Permission to change the parser or the format for C1, D2 and E4.
- Decisions on the icon and the licence (E5; MIT is recommended). If the app is ever distributed, the question of Valve's radar images has to be solved separately.

## How every stage is checked

- One stage is one branch and one PR; push, PR and merge only after the owner's "yes"; `docs/summary.md` and `docs/history.md` are updated.
- Tests follow the rules of `docs/archive/next-plan.md`, sec. 7: the expected values are counted by hand, one or two deliberate mistakes in the logic must be caught.
- Unit and UI tests on the simulator; on iPad 7 only `CS2AnalyzerTests` and the owner's manual check.
- A3, B4, D1 and D2: measurements on iPad 7 before and after.
- Without the permission for the parser `git diff --stat main -- parser-core samples docs/format.md docs/measurements.md` is empty. With it the reference matches byte by byte or is recreated on purpose.
- A1: compare the size of smoke on the radar with a known distance on Mirage and Ancient.
