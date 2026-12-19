# CS2 demo parser in Rust: specification

parser-core is a Rust library that reads a .dem file and returns compact JSON with everything the app needs for a smooth 2D replay of a match. The same library works both on the server and on an iPad.

## 1. Goal and limits of the first version

In the first version the parser works with all the players at once, without choosing one. The first version also includes player statistics, economy (money, buys, inventory) and the position of a dropped bomb. Filtering by one player is left to the app.

The parser is responsible only for parsing: a .dem file in, serde structures out. No network, no web framework, no iOS code inside the library.

## 2. What the parser extracts

A snapshot of every player at every fourth tick, which is about 16 frames a second at 64 ticks a second:

- position X, Y, Z;
- horizontal (yaw) and vertical (pitch) view angles;
- team (T or CT);
- health, zero means dead;
- current weapon.

Grenades:

- types: smoke, HE, flash, fire (incendiary and Molotov are not told apart), decoy;
- who threw it, the tick of the throw, the tick of the explosion or of the end of the effect;
- flight trajectory: positions X, Y, Z in every tick while the grenade is in the air (the flight is short, the size is small);
- the bend of the trajectory after a hit on a wall or the floor is visible from the trajectory itself: CS2 demos have no separate bounce event, so points are written in every tick (and not every 4), and bounces are not singled out;
- for smoke and fire: the start tick, the end tick and the position of the area.

Bomb:

- the tick and position of the plant, who planted it;
- how it ended (explosion or defuse), the end tick, who defused it;
- the position of a dropped bomb before the plant: a position track with a step of 4 ticks, drop and pickup events (tick, player, position).

Economy (per player per round):

- money in every snapshot;
- inventory as a list of changes: armour, helmet, defuse kit, grenades;
- money spent in the buy time.

Statistics (per player for the match and for every round): kills, deaths, assists, damage, headshot percentage, ADR, KAST, flash assists. Counted from the events, no new data from the demo is needed.

Match events:

- start and end of a round with the winning side;
- the tick of the freeze time and the tick when the action starts;
- kills: killer, victim, weapon, headshot, wallbang or through-smoke flag;
- damage;
- a player blinded by a flashbang.

## 3. JSON format

Readability by eye does not matter, so the format is compact: arrays of numbers instead of snapshot objects. The field `schemaVersion` is mandatory so that the format can change without breakage.

Top level: `schemaVersion`, `map`, `tickRate`, `players`, `weapons`, `rounds`.

- `players`: a list with the index, steamId, name and `finalTeam` (the team at the end of the match). Teams swap at half-time, so a player's team in every round is stored in the round itself (`teams`).
- `weapons`: a dictionary of weapon names, the data uses only numbers.
- `rounds`: a list of rounds, each with its number, start and end ticks, the winning side, a shared `ticks` array with a step of 4, player data, `grenades`, `bomb`, `events`.

Player data in a round: separate arrays of the same length as `ticks`: `x`, `y`, `z`, `yaw`, `pitch`, `hp`. The index in an array matches the index in `ticks`. Coordinates are whole numbers in tenths of a game unit, angles are whole tenths of a degree, health is a whole number from 0 to 100. Weapons are stored as a list of changes: pairs of a snapshot index and a weapon number.

A grenade is an object in the `grenades` list with the fields `type`, `thrower`, `throwTick`, `endTick` and the arrays `ticks`, `x`, `y`, `z` for the trajectory. The bomb is an object `bomb` with the fields `plantTick`, `x`, `y`, `z`, `planter`, `endTick`, `endType`, `defuser`.

Events (kills, rounds, blinds, damage) are stored as separate small lists, every entry has a tick.

## 4. How the parser works

The order of work: read the demo header (map, tick rate), split the match into rounds by the start and end events, go through the ticks with a step of 4 and record the state of every player, collect events and grenades separately, then assemble everything into structures and serialize to JSON.

The parser is built on the demoparser2 core. The core takes `&[u8]`, so there is no real streaming: the file is mapped into memory with mmap (the system evicts the pages). Whether this is enough for an iPad with 3 GB of memory is checked in stage 9.

Public interface of the library (`lib.rs`): `parse_file(path, progress)` and `parse_bytes(&[u8], progress)` return `Match` or `ParseError`; `to_json`, `write_json` and `parse_file_to_json` give compact JSON. The progress callback is optional and is needed both by the server and by the indicator in the app. The core gives no hook inside a pass, so the callback is called at step boundaries (events, players, grenades, assembly), `percent` grows monotonically from 0 to 100. Junk input returns an error and does not crash: the demo signature is checked, panics of the core are caught (embedding code must not use `panic = "abort"`).

## 5. Crate structure

The `parser-core/` folder inside the Cargo workspace:

- `Cargo.toml`, dependencies: parser from demoparser2, serde, serde\_json.
- `src/lib.rs`, the public interface.
- `src/parse_demo.rs`, work with the demoparser2 core: events and ticks.
- `src/extract.rs` turns raw data into structures: rounds, snapshots, grenades, the bomb.
- `src/models.rs`, structures with Serialize and Deserialize, which are also the description of the JSON contract.
- `src/error.rs`, error types.
- `tests/`, tests on a small demo and a comparison with the reference JSON from `samples/`.

Rules: no dependencies on Axum, Tokio or platform code. Parsing is synchronous and CPU-heavy, and the caller decides on which thread to run it.

## 6. Known risks

- The CS2 demo format changes after game updates: update the demoparser2 dependency and keep test demos in `samples/`.
- The reference is made from the full 58 MB demo, which is not in git; there is no small demo for CI (the demoparser2 repository has none). Tests on the demo are skipped without it. If CI is needed, a small demo (or Git LFS) is needed.
- JSON size: the full match (24 rounds) gave 19.2 MB (3.3 MB in gzip), half of the previous estimate of 30-40 MB. The parsing time on a Mac is 9 s, the footprint 350 MB; on iPad 7 it is measured (stage 10 below): about 25 s, footprint 750-850 MB. Details are in `docs/measurements.md`.
- Between snapshots a grenade flies in an arc, but straight segments are drawn, so the arc will be slightly angular. Interpolation is added later if this is noticeable.
- The smoothness of player movement at 16 frames a second has to be checked by eye in the app; interpolation of the position and the angle (across 360 degrees by the shortest way) is postponed.

- The last kill of a round comes at the `round_end` tick, and the last snapshot is not later than `endTick`, so it is not visible in `hp`. The app draws such deaths by the `events.kills` list and not only by `hp`.
- Weapon names in events (`ak47`, `hegrenade`, `world`) are the game's internal names, and those in the inventory and the active weapon (`AK-47`, `High Explosive Grenade`) are display names. In the `weapons` dictionary they are different entries. This does not affect the statistics (they do not depend on the weapon), but if the app compares a weapon from events with the weapon in hand, it needs an explicit matching table: comparing ids directly does not work. Also: `healthDmg` in `damage` is raw and may exceed the health left; `stats.rs` caps it by the victim's previous hp.
- Events after `endTick` of the last round are dropped: it is the end of the demo ("kills by the world" when the players disconnect).

## 7. Parser development plan

1. Create a Cargo workspace and the parser-core crate, connect demoparser2.
2. Read the header and print the map, the tick rate and the list of players.
3. Split the match into rounds by events.
4. Record positions, angles, health, team and weapon with a step of 4 ticks.
5. Add kills, the bomb (including a dropped one) and the other events.
6. Add grenades with trajectories (a point in every tick).
7. Add player statistics (counted from the events, `stats.rs`; damage capped by the health left, see the risks).
8. Assemble compact JSON, fix the format in `docs/format.md`, put a reference into `samples/` (done: the compressed full JSON of the test demo, there is no separate small demo, see below).
9. Tests and measurements: file size, time and memory on a real demo (done on the short demo and on a full match, see `docs/measurements.md`).
10. Check the memory use (mmap instead of streaming) on an iPad of the seventh generation. **Done** (stage I10 of the app, through `ios-bridge`): the time and the peak resident memory on the short demo and on a full match are in `docs/measurements.md`, section "iPad 7".
