# demoparser2 (vendored)

Vendored copy of the `parser` and `csgoproto` crates from https://github.com/LaihoE/demoparser
(MIT, see `LICENSE`), commit `ea9a82bff5118d97de64d9384837294e210e5739`. Used by `parser-core` as
path dependencies. The crates are not published on crates.io, and the project needs to change
them (cancelling a parse, stage N2 of `docs/archive/next-plan.md`).

## Differences from upstream

- `csgoproto/build.rs` removed. Upstream clones the *current* `GameTracking-CS2` on every build
  and regenerates `src/protobuf.rs`, so builds on different days could differ. Here
  `csgoproto/src/protobuf.rs` is committed as generated from `GameTracking-CS2` commit
  `cce7bf1f190144c1c08fb0fe75fd3c9514f2637f` (the commit the server was tested with; the previous
  `PROTO_COMMIT` of the `Dockerfile`). `prost-build` is no longer a build dependency.
- Removed: `csgoproto/src/main.rs` and `csgoproto/src/parser.rs` (the generator tool for
  `maps.rs`/`message_type.rs`), `parser/src/bin/` (benchmark), `[profile.*]` sections of both
  `Cargo.toml` (ignored in non-root packages anyway), the sample demo, benchmarks and docs.
- Excluded from the workspace (`exclude = ["third_party"]` in the root `Cargo.toml`), so
  `cargo test --workspace` and `clippy` do not touch this code. Upstream tests in
  `parser/src/e2e_test.rs` need `test_demo.dem` next to the crate and are not run.
- Cancellation (stage N2): `ParserInputs.cancel: Option<Arc<AtomicBool>>`, a new
  `DemoParserError::Cancelled`, and one relaxed atomic load per demo frame at the top of the two
  frame loops (`first_pass/parser.rs` `FirstPassParser::parse_demo` and `second_pass/parser.rs`
  `SecondPassParser::start`; the second-pass parser copies the flag from the settings). All
  `ParserInputs` literals got `cancel: None`. No behaviour change when the flag is `None`/unset;
  full-match parse time unchanged within noise. Tests: `parser-core/tests/cancel.rs`.
- Planted bomb timer (stage N7b): the planted bomb (`CPlantedC4`) is tracked as its own entity
  (`EntityType::PlantedC4`, `SecondPassParser::planted_c4_entity_id`, set on creation and cleared on
  deletion) and `CPlantedC4.m_flC4Blow` (`PropType::PlantedC4`, `maps.rs`) can be requested like a game
  rules property. For this `is_grenade_or_weapon` no longer treats `CPlantedC4` as a weapon class (its name
  contains "C4"), and `should_emit_prop_to_listen` lets its properties through. Tests:
  `parser-core/tests/sample_demo.rs::game_clock_matches_the_game_rules` and the shared invariants.
- Reserve ammunition (stage N7c): `m_pReserveAmmo` is an array of two elements that share one property
  id, so the value kept flipping between them (a weapon showed e.g. 0 or 1 instead of 90). `get_propinfo`
  (`first_pass/sendtables.rs`) now ignores every element but the first. Tests:
  `parser-core/tests/sample_demo.rs::reserve_ammo_is_the_games_own_count`.
- Any further local change must be listed here.

## Updating

To move to a newer demoparser2: copy the two crates again, redo the changes above, regenerate
`protobuf.rs` with `prost-build` from a chosen `GameTracking-CS2` commit, and re-apply the local
changes from the list.
