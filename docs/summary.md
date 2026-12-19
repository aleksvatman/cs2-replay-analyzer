# Summary: current state

What the project can do now, its key decisions and what is left. Updated in every PR; what each PR did is in `docs/history.md`. Details: `docs/ipad-doc.md` (the app), `docs/parser-doc.md` (the parser), `docs/format.md` (JSON format), `docs/measurements.md` (measurements), `CLAUDE.md` (architecture and data quirks).

## State

The iPad app works on iPad 7 and parses demos on the device. All its plans are finished: I0-I10 (`docs/ipad-doc.md`, sec. 14; I5 is cancelled), N1-N8 (`docs/archive/next-plan.md`), drawing (`docs/archive/drawing-plan.md`), team tables, English and loading indicators (`docs/archive/interface-plan.md`).

## The app

- Import of a `.dem` from Files with progress and cancelling; a cache with a size limit; two bundled matches.
- Match and round screens: two team tables with statistics, the list of rounds.
- Round replay: players, grenades, the bomb, the kill feed, the in-game timer, ammo, layers, team and player highlighting, the timeline and speed control.
- Drawing over the replay: pen, shapes, eraser, undo.
- Radar calibration of 18 maps; the radar images are not in git (`Resources/Maps/README.md`).

Tests: 221 unit tests and 12 UI tests on the simulator; the UI tests are not run on a real iPad.

## The parser

- Header: map, `tickRate` (counted as ticks / game time of the first round, 64 as a fallback), players.
- Rounds: number, start and end ticks and the end of the freeze time, winner and reason, every player's team in every round (teams swap at half-time).
- Snapshots every 4 ticks: position, angles, hp (0 = dead), weapons as a list of changes, money, inventory as a list of changes, money spent in the buy time.
- Events: kills (headshot, wallbang, through smoke), damage, blinds.
- Bomb: plant, explosion or defuse, a dropped bomb (track, drop, pickup).
- Grenades: smoke, HE, flash, fire (Molotov and incendiary are one type), decoy. The trajectory in every tick; bounces are not singled out, the bend after a hit is visible from the trajectory. Smoke and fire have an area.
- Statistics (`stats.rs`): kills, deaths, assists, damage, headshot percentage, ADR, KAST, flash assists, blinded enemies; for the match and by rounds.
- Public API: `parse_file`, `parse_bytes`, `to_json`, `write_json`, `parse_file_to_json`, a progress callback. Junk input gives `Err` (a check of the signature `PBDEMS2\0` + `catch_unwind`); embedding code must not be built with `panic = "abort"`.

## Key decisions

- The demoparser2 core (a git dependency on a pinned commit, not from crates.io; vendored since PR No. 33) takes `&[u8]`, there is no streaming: the file is read through mmap.
- The demo is read three times: events and roster, player ticks, projectiles (the core does not collect events and entities together in one pass).
- Steam ids are read as `u64`, property names are translated with `FRIENDLY_NAMES_MAPPING`.
- The format is versioned with `schemaVersion`; whole numbers in tenths for coordinates and angles.
- A deviation from the original specification by the owner's decision: v1 includes a dropped bomb, statistics and economy.
- Grenade bounces and the difference between Molotov and incendiary were removed by the owner's decision.

## Data quirks

- The last kill of a round comes at the `round_end` tick, and the last snapshot is not later than `endTick`: draw by `events.kills`.
- Weapon names in events (`ak47`) and in the inventory (`AK-47`) differ; an empty weapon → `unknown`.
- `healthDmg` is raw, `stats.rs` caps it by the victim's remaining hp; team damage and suicides do not go into the statistics.
- Events after `endTick` of the last round are dropped; the bomb can be planted after the round is won.
- `round_end` comes in two forms: numbers (an old demo) and strings `"CT"`/`"t_killed"` (a new one); before the first round comes a service `round_end` with number 0.
- The core gives projectile columns in `df` and not in `projectiles`.

## Parser tests

- `tests/sample_demo.rs`: the short demo, a byte-by-byte comparison with the reference `samples/test_demo.expected.json.gz`, a junk input test.
- `tests/full_match.rs`: the full match NAVI vs Falcons (24 rounds, score 11:13), control values: kills 154, deaths 156; grenades: smoke 170, flash 156, HE 99, fire 135; bomb: 8 explosions, 3 defuses.
- `tests/common`: common invariant checks (array lengths, ranges, event bounds).
- The demos are not in git (`samples/*.dem` in `.gitignore`); tests on them are skipped without the files. Full match: `cargo test --release -p parser-core --test full_match`.
- Unit tests in `extract.rs` on synthetic data.

## Measurements (Apple M1 Pro)

| | Short demo (58 MB, 10 rounds) | Full match (410 MB, 24 rounds) |
|---|---|---|
| Time | 1.3 s | 9.0 s |
| Footprint | about 100 MB | 350-370 MB |
| RSS | about 185 MB | about 900 MB |
| JSON | 5.3 MB (0.84 MB gz) | 19.2 MB (3.3 MB gz) |

The first estimate for iPad 7 was 40-55 s with a footprint of about 350 MB; measured in PR No. 30: about 25 s.

## What is left

- Postponed by the owner: N10 (timeline), see `docs/archive/next-plan.md`. Of N11 (more maps) the lower levels of Nuke, Train and Vertigo are left.
- Not checked: overtime and pauses (neither of the two demos has them), maps other than Mirage and Ancient (there are no demos of them).
- There is no small demo for CI (it or Git LFS is needed).
- Risk: the demo format changes with game updates (two formats of `round_end` have already been met).
- Interpolation of the position and the angle was added in I4 after the owner's remark (it was jerky at 16 frames a second); the smoothness after that has not been checked again on the device.
- The Axum server: stages S1-S9 are merged into `main` (`docs/server-doc.md`). Left: a check on a real VPS with HTTPS.
- Screen rotation is not checked automatically (a known mismatch in `XCUIDevice`/the simulator between "device orientation" and "interface orientation", not a bug of the app); a manual check on iPad 7 is needed.
- Importing a demo (I9) is not checked by hand to the end through the real Files picker on the device (choosing a file → progress → an open match); the logic itself is checked by an end-to-end unit test through the real bridge, but interaction with the system Files UI was not automated; the owner's manual check on iPad 7 is needed, as with screen rotation.
- When new functions are added to the C interface of `ios-bridge`, Xcode may not notice that the header of the `.xcframework` has changed (the Clang module cache is not in the build dependency graph); if "cannot find X in scope" appears after such a change, `rm -rf ~/Library/Developer/Xcode/DerivedData/ModuleCache.noindex` and a rebuild help.
