# N1. Research: where the parsing of a demo can be interrupted

> **Outcome (2026-11-30):** the owner chose option B through vendoring. Implemented: vendoring and switching the dependency (stage N1b, PR No. 33), a cancel flag in the demoparser2 loops and `CancelToken` in `parser-core` (N2, PR No. 34), the C interface of `ios-bridge` (N3, PR No. 35). Below is the original research; the differences from what was done are noted in sec. 3a.

Stage N1 of plan II (`docs/archive/next-plan.md`). Research only: the code was not changed. Date: 2026-11-30. demoparser2 version: commit `ea9a82bf` (pinned in `parser-core/Cargo.toml`).

## 1. How the parsing works now

`parser-core` calls `Parser::new(inputs, ParsingMode::ForceSingleThreaded).parse_demo(data)` **three times** (`parse_demo.rs`, lines 47, 242, 368, 472): events, player ticks, projectiles. Every call makes two steps inside:

1. `FirstPassParser::parse_demo`: a quick pass over the file (`first_pass/parser.rs`, the `loop` from line 95), about 0.06 s in repeated calls. Only in the first call it is longer (0.08-0.78 s, a cold file cache).
2. `SecondPassParser::start`: the main loop over the demo frames (`second_pass/parser.rs`, the `loop` from line 94). Almost all the time goes here, because entity updates are decoded.

The mode is forced to a single thread, so `rayon` does not take part in our path (in the measurement the process uses 95-99% of one core).

**demoparser2 has no cancel hook.** The repository has nothing for `cancel`, `abort`, `AtomicBool` or `should_stop`. Both loops are ordinary `loop`s over frames which end only at the end of the file, on `DemStop` or on an error. There is no callback, iterator or flag in `ParserInputs` either. The error `OutOfBytesError` turns into an ordinary `break` in these loops and counts as a normal end of the file, so it cannot be slipped in from outside.

## 2. Measuring the length of the steps

Full match (410 MB), Mac M1 Pro, release, two runs in a row (`CS2_PROF=1`, the moments by progress):

| Step | Mac, s | Estimate for iPad 7 (×2.8), s |
| --- | --- | --- |
| Pass 1: events (`Events`) | 2.5-2.6 | about 7 |
| Pass 2: player ticks (`Players`) | 4.0-4.1 | about 11.5 |
| Pass 3: projectiles (`Grenades`) | 2.9-3.0 | about 8 |
| Assembly (`Assemble`) | 0.3 | about 1 |
| Total | about 9.8 | about 25-27 (measured 25.2-25.4) |

The factor 2.8 is the ratio of a full parsing on iPad 7 to the Mac from `docs/measurements.md`. The distribution by steps on the iPad itself was not measured, it is an estimate.

## 3. Options

**Option 0. Interface only.** The sheet closes, the result is dropped, and the parsing goes on in the background to the end. This does not remove the load or the memory (about 850 MB). Not done as a separate stage.

**Option A. Checking a flag between the steps, without changing demoparser2.** `CancelToken` is checked at the boundaries of the four steps and in the assembly loop. Changes only in `parser-core`, foreign code is not touched.
- The cancelling delay equals the rest of the current step: in the worst case about 11-12 s on the iPad (pass 2), on average about a third of the total time, that is 6-9 s. For a parsing of 25 s it is almost a half: the user pressed "Cancel" and waits for the memory to be freed.
- Plus: nothing external is needed.

**Option B. Changing demoparser2 (a fork).** An optional `cancel: Option<Arc<AtomicBool>>` is added to `ParserInputs`, a new variant `Cancelled` to `DemoParserError`, and in both frame loops (`first_pass/parser.rs:95`, `second_pass/parser.rs:94`) the flag is checked at every iteration. Estimate of the change: about 15-25 lines in 3-4 files.
- The cancelling delay is of the order of milliseconds (one demo frame). On returning `Err` the call unwinds, the memory is freed at once.
- Minus: our own fork of `LaihoE/demoparser` is needed, because the crate `parser` is not published on crates.io and is pinned by a git commit. `parser-core/Cargo.toml` switches to the fork (`git = ..., rev = ...`), in the `Dockerfile` `PROTO_COMMIT`/the dependency is updated if needed. A fork is a new public repository in your GitHub account, so it is created only after your "yes". The change will have to be carried over at every demoparser2 update.
- Vendoring (checked, see sec. 3a) turned out more practical than a fork: the code of `parser` and `csgoproto` takes only about 2.6 MB, no new repositories are needed.

**Option C. Proposing the change upstream** (`LaihoE/demoparser`). The timing does not depend on us and acceptance is not guaranteed. It can go in parallel with B, but cannot be relied on.

**Option D. Forced termination of a thread or process.** On iOS an app cannot start child processes, and a Rust thread cannot be killed safely (leaks and corrupted state). Not considered.

## 3a. Checking the vendoring (2026-11-30)

In a temporary copy of the project (not in the repository) `parser` and `csgoproto` were put into `third_party/demoparser/` **without** `GameTracking-CS2`, `target`, `test_demo.dem` and without `csgoproto/build.rs`, and `parser-core` was connected through `path`. The result:

- The size of the vendored code is 2.6 MB (`parser/src` 1.5 MB, `csgoproto/src` 1.1 MB, of which the generated `protobuf.rs` is 474 KB).
- `cargo test --release -p parser-core` passes completely, including the byte-by-byte comparison with the reference `output_matches_the_reference_json` (tests on the full match are skipped in the copy: the demo is not there).
- `parser-core` builds for `aarch64-apple-ios` and `aarch64-apple-ios-sim`.
- A side finding (checked on the temporary copy): at every build `csgoproto/build.rs` clones `GameTracking-CS2` from the network and **regenerates** `protobuf.rs`; the working copy already differs from the committed one (216 additions, 147 deletions). So builds without a pinned commit are not deterministic now, and the `Dockerfile` works around it with `PROTO_COMMIT`. Vendoring with a fixed `protobuf.rs` and without `build.rs` makes the build reproducible and offline. **Difference from what was done:** the check on the copy used the `protobuf.rs` from the committed state `ea9a82b`; PR No. 33 commits instead the one generated from `GameTracking-CS2` `cce7bf1f` (the commit of the former `PROTO_COMMIT`, on which all the previous builds and measurements were made), so that the behaviour does not change. The reference passes with both.
- Not checked in the copy (checked later in PR No. 33): `ios-bridge` in Xcode and on a device, the full match. By the owner's decision the server and the `Dockerfile` are neither checked nor changed (the image is needed only by the server, which is not used).

New recommendation: implement option B as **vendoring in `third_party/demoparser/`**, not a fork.

## 4. Recommendation

Do **option B** (a fork with a flag check in two loops), and leave the `parser-core`/`ios-bridge`/app block of `docs/archive/next-plan.md` (N2-N4) unchanged: the cancel token in our API is needed with any option. If you do not want to create a fork, we do **option A** as it is in the plan: it gives correct cancelling without leaks, but with a wait of up to several seconds (by estimate up to 12 s on the iPad).

It can also be done in two steps: N2-N4 first on option A (a flag between the steps), later replace the check with the fork without changing the API (the token is the same, only the depth of the check changes). Then the user gets working cancelling quickly, and the cancelling speed improves in a separate small PR.

## 5. What is needed from the owner

1. Choose an option: A, B, or A now and B later.
2. If B or A+B: allow vendoring `parser` and `csgoproto` in `third_party/demoparser/` (about 2.6 MB of foreign code in the repository, the original licence is kept) and changing the `parser-core` dependency to `path`. This changes `parser-core/Cargo.toml` and perhaps `Dockerfile`/`server`, so your "yes" is needed. A GitHub fork remains as an alternative.

## 6. Limits of this research

- The change of option B was neither built nor run, the estimate is based on reading the loops. The real cancelling delay will be checked by a test in N2/N3.
- The length of the steps on the iPad itself was not measured (an estimate from the Mac and the common factor).
- The time of the cold first call (up to 0.78 s in one of the two runs) is related to the file cache and is not in the estimate.
