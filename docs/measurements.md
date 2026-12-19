# parser-core measurements

Taken on an Apple M1 Pro, 16 GB, macOS, `cargo build --release`, rustc 1.89. Two demos: the short `samples/test_demo.dem` (de_mirage, 58 MB, 56 705 ticks, 10 rounds) and a full official match `samples/natus-vincere-vs-falcons-m1-ancient.dem` (de_ancient, NAVI vs Falcons, 410 MB, about 207 thousand ticks, 24 rounds, score 11:13 by the parser's result). Neither is in git. Command: `/usr/bin/time -l cargo run --release -p parser-core --example parse -- samples/test_demo.dem out.json`.

## Full match (410 MB, 24 rounds)

| Metric | Value |
|---|---|
| Time | 9.0 s (two runs: 9.02 and 9.03) |
| Peak footprint | 350-370 MB |
| Maximum RSS | about 900 MB (includes the mapped file of 410 MB, which the system can evict) |
| Compact JSON | 19.2 MB |
| JSON gzip | 3.3 MB |
| Player snapshots | 50 071 (10 players each) |
| Grenade trajectory points | 87 676 (561 grenades) |

Time by steps (s): events 2.7; player snapshots 3.8; projectiles 2.5; assembly 0.3.

JSON breakdown: `tracks` 83%, `grenades` 10%, `bomb` 4%, `ticks` 1%, the rest (events, summaries, statistics) less than 1%.

What the full match showed:

- The time per tick is higher than on the short demo (23 thousand ticks/s vs 44 thousand): Ancient has more entities and moving players. The previous estimate of 4 s for 170 thousand ticks was too optimistic, in reality it is 9 s.
- The footprint is 350 MB instead of the estimated 250-300 MB. Most of it is the columns of the tick pass and the projectile records.
- The JSON size is 19.2 MB against the estimate of 15-16 MB: the rounds were longer than average (many rounds of 40-50 s).
- The estimate for iPad 7 was 4-6 times slower than the Mac (40-55 s). It is measured now (section "iPad 7" below): in reality about 25 s, roughly 2.8 times slower.

## Short demo (58 MB, 10 rounds)

### Time

| Step | Time |
|---|---|
| Pass 1: events, roster, rounds | 0.3 s |
| Pass 2: player snapshots | 0.5 s |
| Pass 3: projectiles | 0.4 s |
| Assembly and statistics | 0.1 s |
| **Total** | **1.3 s** (stable over three runs) |

About 44 thousand ticks a second. The time grows linearly with the demo length: the tick search in the `wanted_ticks` list was checked separately (a list 20 times longer did not change the time), there is no quadratic growth.

The estimate for a full match based on this demo (4 s) turned out too low, see above.

### Memory

| Metric | Value |
|---|---|
| Peak footprint (physical memory of the process) | about 100 MB |
| Maximum RSS | about 185 MB |

The difference is the pages of the mapped demo file (58 MB), which the system evicts when memory is short. The three passes use one mapping of the file. The memory is proportional to the number of snapshots and projectile records, not to the file size. The app limit on an iPad with 3 GB is about 1.4-2 GB (an estimate, not checked); there is a margin in the footprint, but it has to be confirmed on a device.

### JSON size

| Variant | Size |
|---|---|
| Compact JSON | 5.3 MB |
| gzip | 0.84 MB |

Breakdown by sections (compact JSON, 5.18 MB):

| Section | Size | Share |
|---|---|---|
| `tracks` (player snapshots) | 4.3 MB | 85% |
| `grenades` (trajectory in every tick) | 0.47 MB | 9% |
| `bomb` | 0.18 MB | 3% |
| `ticks` | 0.07 MB | 1% |
| the rest (events, statistics, summaries) | less than 0.02 MB | less than 1% |

Inside `tracks`: the coordinates `x`, `y`, `z` take about 2.3 MB, the angles `yaw`, `pitch` about 1 MB, `money` 0.54 MB, `hp` 0.43 MB, weapons and inventory less than 0.04 MB.

The full match gave 19.2 MB (3.3 MB in gzip), see above: about half of the specification's estimate (30-40 MB).

If the size becomes a problem, the cheapest measures are: `money` rarely changes and can be stored as a list of changes; positions can be encoded as differences from the previous snapshot.

## iPad 7 (`ios-bridge`, stage I10 of the app)

Taken on a real iPad of the 7th generation (A10 Fusion, 3 GB of memory, iPadOS 18), through the C interface of `ios-bridge` (`cs2_parse_file`, a release build of the bridge, the same one that goes into the app). The time is `CFAbsoluteTimeGetCurrent()` around the call; the memory is the peak resident memory (`mach_task_basic_info.resident_size`), polled by a separate thread every 50 ms during the parsing (`CS2AnalyzerTests/LocalParserPerformanceTests.swift`, `PeakMemoryTracker.swift`; both tests are skipped without the `.dem` files, which are copied to the app's `Documents` beforehand with `xcrun devicectl device copy to`, see `docs/summary.md`). The same two demos as in the Mac measurements above.

| Metric | Short demo (58 MB, 10 rounds) | Full match (410 MB, 24 rounds) |
|---|---|---|
| Time (two runs) | 4.1 s; 4.1 s | 25.2 s; 25.4 s |
| Resident memory growth during the parsing | 73-129 MB | 748-765 MB |
| Peak resident memory (absolute) | 220-314 MB | 838-855 MB |
| Result (gzip) | 841 KB | 3292 KB (3.3 MB) |

What the measurements showed:

- The time is much better than the estimate in `docs/parser-doc.md` sec. 6 (40-55 s for a full match): in reality about 25 s. iPad 7 is about 2.8 times slower than a Mac M1 Pro (9.0 s), not 4-6 times as assumed. The short demo is about 3.2 times slower than on the Mac (1.3 s).
- The result size (3292 KB) equals the Mac measurement (3.3 MB) up to rounding: parsing on the device gives the same result as on the Mac, as it should (the same `parser-core`).
- The peak resident memory on the full match is 838-855 MB, noticeably below the estimated app limit on iPad 7 (1.4-2 GB, the estimate itself is not checked): there is a margin. The spread of the peak between runs (220 MB for the short demo against 314 MB when measured right after the full match in one process) is memory the process has not yet returned to the system after the previous parsing, not the contribution of the short demo itself; to compare with the Mac measurements, the resident memory growth during a particular call (the row above) is more telling.
- Both measurements were taken with demos already copied to the app's `Documents` (not bundled): the file path is no different from what `fileImporter` + `withDemoFileAccess` give in the real scenario (`Storage/DemoFileAccess.swift`).

## What the tests check

`cargo test --release -p parser-core` (tests on demos are skipped without the files; in a debug build the full match takes minutes, so run in release):

- common invariants (`tests/common`) on both demos: array lengths equal `ticks`, the snapshot step is 4, hp is 0..100, angles and money are in range, nobody comes back to life in a round, nobody dies twice, all the player and weapon indices point to existing entries, the bomb agrees with the round reason (reason 1 means an explosion, 7 a defuse), in elimination rounds the losing side has at most one player alive at the end, the statistics totals equal the sum over the rounds;
- full match: 24 rounds, each has a winner and a reason, the score is 11:13, the fives do not split between sides, the sides swap between rounds 12 and 13, the numbers of kills, grenades and bomb ends (the control numbers are our own output, there is no external source);
- short demo: the numbers of grenades and areas match the demo events, byte-by-byte equality with the reference `samples/test_demo.expected.json.gz`, repeatable output;
- bad input (empty, junk, another format, a truncated demo, no file) gives an error and not a crash.

## Found while checking the full match

- `round_end` in the new demo has the winner and the reason as strings (`"CT"`, `"t_killed"`), in the old one as numbers. At first all 24 rounds came out without a winner; fixed, both formats are supported.
- Before the first round there is a service `round_end` with number 0 and no data, it is ignored.

## Not checked

- Overtime: neither demo has it.
- Matches without `begin_new_match`, demos with pauses and time-outs, other modes.
- Demos after game updates: the format changes, the demoparser2 dependency is pinned to a commit.
