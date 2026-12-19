# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## State of the repository

All the documents, code comments and interface texts are in English (owner's decision, plan IV); the one exception is `docs/overview-uk.md`, an overview of the project in Ukrainian, which is not translated. The specification remains the source of truth:

- `docs/parser-doc.md`: specification of the `parser-core` crate; `docs/format.md`: the current JSON format (what is implemented, what is planned).
- `docs/archive/plan.md`: plan of the whole project (Axum server, `ios-bridge`, SwiftUI iPad app). The parser is only its first part.
- `docs/server-doc.md`: server specification (API, parsing queue, storage, security, deployment, stages S1-S9). Implemented stages: S1 (skeleton: config, `/health`, errors, shutdown), S2 (`storage.rs`: match directory, `meta.json`, recovery after a restart), S3 (`POST /matches`: streaming upload to disk, deduplication), S4 (`jobs.rs`: parsing queue with limits, writing `match.json.gz`; the server depends on `parser-core` only as a library), S5 (`api/matches.rs`: list, status with progress, serving JSON with compression and `ETag`, deletion), S6 (`auth.rs`, `limits.rs`: `Authorization: Bearer` token, rate limit, limits on uploads and on the number of matches), S7 (tests of a restart and of serving a real demo, `server/scripts/load-test.sh`, server measurements in `docs/measurements.md`), S8 (`retention.rs`: cleanup by `RETENTION_DAYS`; `POST /matches/{id}/reparse`) and S9 (deployment: `Dockerfile`, `deploy/` with Compose, Caddy and instructions, `server healthcheck`). `docs/ipad-doc.md`: specification of the iPad app and the `ios-bridge` bridge (models, radar, replay, network, cache, local parsing, stages I0-I10); the app itself is in `ios-app/`, its later plans are `docs/archive/next-plan.md`, `docs/archive/drawing-plan.md` and `docs/archive/interface-plan.md`. demoparser2 (the crates `parser` and `csgoproto`) is in the repository in `third_party/demoparser/` (README there: source commit, differences from the original, how to update); the protobuf code `csgoproto/src/protobuf.rs` is committed, `build.rs` is removed, the build needs no network; start with `cargo run -p server`, tests with `cargo test -p server`.

Implemented in `parser-core` (stages 1-9): header, players, rounds, snapshots every 4 ticks, economy, `tickRate` inference, events (kills, damage, blinds) and the bomb, including a dropped one, grenades with trajectories and smoke/fire areas, player statistics (`stats.rs`). Measurements: `docs/measurements.md`. Left by `docs/parser-doc.md` sec. 7: a check on a full match and memory/time on an iPad (stage 10).

Commands: `cargo test -p parser-core` (the integration test is skipped without `samples/test_demo.dem`, demos are not in git); `cargo run --release -p parser-core --example parse -- samples/test_demo.dem [out.json|out.json.gz]` prints JSON (to stdout if no path is given) and progress to stderr; the examples `events`, `ticks` and `proj` are debug dumps of raw demoparser2 data.

Reference: `samples/test_demo.expected.json.gz` (the full JSON of the test demo, compressed). The test `output_matches_the_reference_json` compares with it byte by byte. If the format is changed on purpose, recreate the reference with the `parse` command above and the output `samples/test_demo.expected.json.gz`, and commit it. Without `samples/test_demo.dem` the tests on the demo are skipped. Full match (`samples/natus-vincere-vs-falcons-m1-ancient.dem`, 410 MB, not in git): `cargo test --release -p parser-core --test full_match` (very slow in debug).

**Deviation from the specification:** by the owner's decision the first version of the parser includes the position of a dropped bomb, player statistics and economy (money, buys, inventory). The documents (`docs/parser-doc.md`, `docs/archive/plan.md`, `docs/format.md`) are already updated for this decision.

## Process

Before every push of a branch for a PR, update `docs/summary.md` (the current state: what is implemented, tests, measurements, what is left) and add an entry about the PR to the end of `docs/history.md`. Commit both in the same branch before the push, also in PRs with documentation only. If the PR changes what the user sees, the build or the layout of the repository, update `README.md` too.

Finished plans and research are in `docs/archive/` and are not updated. The rules for unit tests (`docs/archive/next-plan.md`, sec. 7) stay in force.

Work on the server (`server/`) must not change `parser-core/`, `samples/`, `docs/format.md` and `docs/measurements.md`. If a parser change is really needed, first describe to the owner what to change and why, and wait for confirmation; without it do not touch the parser. Before a commit check that `git diff --stat main -- parser-core samples docs/format.md docs/measurements.md` is empty.

## Architecture (planned)

`parser-core` is a Rust library: `.dem` → compact JSON for a 2D replay. The same code must build for the server and for iOS (a static library through `ios-bridge`), so:

- no dependencies on Axum, Tokio, the network or platform code; only `parser` (the demoparser2 core), `serde`, `serde_json`;
- the API is synchronous (CPU-heavy); the caller chooses the thread. Public: `parse_file(path, progress)`, `parse_bytes(&[u8], progress)`, `to_json`, `write_json`, `parse_file_to_json`; `progress: Option<&mut dyn FnMut(Progress)>` is called at step boundaries (the core gives no hook inside a pass). Junk input gives `Err`: the signature `PBDEMS2\0` is checked, panics of the core are caught with `catch_unwind`, so embedding code (`ios-bridge`) must not be built with `panic = "abort"`;
- the demoparser2 core takes `&[u8]`, so there is no streaming: the file is read through mmap. Whether the memory is enough on iPad 7 (3 GB) is to be checked in stage 9. The core does not collect events and entity state in one pass, so `parse` reads the demo three times (events and roster, player ticks, projectiles).
- property names for the tick pass are translated with `parser::maps::FRIENDLY_NAMES_MAPPING`; read steamid as `u64` (`f64` loses precision).

Modules: `lib.rs` (interface), `parse_demo.rs` (all communication with demoparser2: events and ticks), `extract.rs` (raw data → rounds, snapshots, grenades, bomb), `models.rs` (serde structures = JSON contract), `error.rs`. Tests are on a small demo with a reference JSON from `samples/`; the format is fixed in `docs/format.md`.

## JSON contract (important invariants)

- Mandatory `schemaVersion`; top level: `map`, `tickRate`, `players`, `weapons`, `rounds`.
- Snapshots every 4 ticks; a round has one shared `ticks` array, every player has arrays `x,y,z,yaw,pitch,hp` of the same length (the index matches `ticks`).
- Whole numbers: coordinates and angles in tenths; hp 0-100, `hp == 0` means dead (there is no separate flag).
- The team is stored once per player; weapons are a list of changes `(snapshot index, id)` + the `weapons` dictionary.
- Events (kills, damage, blinds, rounds) are separate short lists with the tick in every entry.
- Game timer and ammo (stage N7b): a round has `gameTimes`, `roundStarts`, `roundTime`, and the bomb has `blowTime` (the in-game timer is read from the game rules and the planted bomb, not inferred); a player has `clip`/`reserve` (ammo of the active weapon in every snapshot; `-1` if unknown or dead; the reserve is read from the first element of the `m_pReserveAmmo` array, see the README of the vendored parser).
- Grenades: the trajectory is in every tick (the bend after a hit on a wall is visible by itself), there are no separate bounce points; molotov and incendiary are one type `fire`.

## Known data quirks (do not lose)

- The last snapshot of a round is not later than `endTick`, and the last kill comes at the `round_end` tick: it may be missing in `hp`, draw by `events.kills`.
- Weapons in events (`ak47`) and in the inventory/active weapon (`AK-47`) are named differently, they are different entries in `weapons`; statistics (stage 7a) need a matching table.
- `damage[].healthDmg` is raw: `stats.rs` caps it by the victim's previous hp (hp starts at 100 in every round). Team damage and suicides do not go into the statistics.
- Events after `endTick` of the last round are dropped (the end of the demo).
- CS2 has no grenade bounce event and bounces are not inferred: the grenade trajectory is written in every tick (`grenades[].ticks/x/y/z`), the bend after a hit is visible by itself. Molotov and incendiary are one type `fire`. The core gives projectile columns in `df` and not in `projectiles` (which is empty).
- `round_end` comes in two forms: numbers (an old demo) and strings `"CT"`/`"t_killed"` (a new one); `parse_demo.rs` brings both to number codes. Before the first round comes a service `round_end` with number 0, it is ignored.
