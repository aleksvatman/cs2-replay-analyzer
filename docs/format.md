# JSON format (schemaVersion 1)

The contract between `parser-core`, the server and the app. The source of truth in the code: `parser-core/src/models.rs`. Any incompatible format change raises `schemaVersion`.

Serialization: `parser_core::to_json` / `write_json` give compact JSON (no spaces), keys in `camelCase`, tuples (`kills`, `damage`, `blinds`, `inventory`, `weapon`) are arrays. Reference: `samples/test_demo.expected.json.gz`.

Status: the top level, `players`, rounds, player snapshots with economy, events, the bomb, grenades and statistics are implemented (stages 3-7a). Everything else below is marked "planned" and is not in the code yet.

## Top level

| Field | Type | Description |
|---|---|---|
| `schemaVersion` | number | Format version, now 1 |
| `map` | string | Map name, for example `de_mirage` |
| `tickRate` | number | Ticks per second. The demo does not give the rate: it is counted as ticks / `game_time` over the first round, 64 if that fails |
| `players` | list | Players of the match |
| `weapons` | list of strings | Dictionary of weapon and item names: the data holds only indices (in order of first appearance) |
| `rounds` | list | Rounds in order |
| `stats` | object | Player statistics (planned, stage 7a) |

## players

`{ index, steamId, name, finalTeam }`. `index` is used everywhere as a reference to the player. `finalTeam` is `"T"`, `"CT"` or `null`: the side at the end of the match. Teams swap at half-time, so the team in a particular round is stored in the round (`teams`, planned, stage 4).

## rounds

Now:

| Field | Description |
|---|---|
| `number` | Number from 1, overtime continues the count |
| `startTick` | Tick of the round start (`round_start`; for the first round not earlier than `begin_new_match`) |
| `freezeEndTick` | End of the freeze time (`round_freeze_end`), `null` if the round ended earlier (surrender) |
| `endTick` | Tick of `round_end` |
| `winner` | `"T"`, `"CT"` or `null` |
| `reason` | The game's reason code: 1 bomb exploded, 7 defused, 8 all T killed, 9 all CT killed, 18 CT surrendered. Unknown codes are passed as they are |

Rounds are assembled like this: everything before `begin_new_match` (warm-up, restarts) is dropped; a round exists only if it has a start and an end, a round cut off at the end does not get into the result.

Snapshots (stage 4). All the arrays of a player are as long as `ticks`; index `i` always means snapshot `i`.

| Field | Description |
|---|---|
| `ticks` | Snapshot ticks: `startTick`, +4, +8, ... up to `endTick` (freeze time included) |
| `teams` | Side of every player in this round (`"T"`, `"CT"`, `null`), index = `players[].index` |
| `tracks` | Player data, index = `players[].index` |
| `gameTimes` | Game time of the demo (`game_time`) in every snapshot, milliseconds. It is not a function of the tick: pauses and time-outs stop the game time |
| `roundStarts` | `m_fRoundStartTime` in every snapshot, milliseconds of game time: the moment when the main round time starts (the end of the freeze time). Before it the in-game timer counts down the freeze time |
| `roundTime` | Length of the main round time, seconds (`m_iRoundTime`, 115 in competitive mode), `null` if the demo did not give it |

**The in-game timer** is computed from these fields without assumptions: before the end of the freeze time (`gameTimes[i] < roundStarts[i]`) it shows `roundStarts[i] - gameTimes[i]`; in the main time `roundTime * 1000 - (gameTimes[i] - roundStarts[i])`; after the bomb is planted (`bomb.plantTick`) it is replaced with the bomb timer `bomb.blowTime - gameTimes[i]`. Seconds on the screen are rounded up. The fields were added after stage 9 without changing `schemaVersion` (the format was extended, the old fields did not change); a match parsed by an old version does not have them.

`tracks[p]`:

| Field | Description |
|---|---|
| `x`, `y`, `z` | Position, whole tenths of a game unit. A dead player keeps the last known position |
| `yaw`, `pitch` | Whole tenths of a degree: yaw -1800..1800, pitch -900..900 |
| `hp` | 0..100, `0` means dead |
| `weapon` | Changes of the active weapon: pairs `[i, weapon id]` (the first entry is in the first snapshot with the player alive) |
| `money` | Money in every snapshot |
| `clip`, `reserve` | Ammo of the active weapon in every snapshot, as the game gives it (`m_iClip1`, `m_pReserveAmmo`): in the magazine and the reserve in rounds (AK-47 with a full reserve 90/90, the P2000 pistol 13/52). `-1` if unknown or the player is dead (outdated values of a dead player are not shown). For a knife and grenades the values are not ammo (`clip` 0, `reserve` 0 or 1), so they are worth showing only for firearms. `m_pReserveAmmo` is an array of two elements; the first one is taken as the reserve, the second is ignored |
| `inventory` | Inventory changes: `[i, armour, flags, [item ids]]`. Flags: bit 0 helmet, bit 1 defuse kit. There is an entry in the first snapshot and at every change |
| `spent` | Spent in the buy time: `cash_spent_this_round` in the last snapshot before the end of the freeze time |

For a dead player `weapon` and `inventory` are not updated (the state before the death stays). A player missing from the tick data counts as dead.

### events (stage 5)

Short lists of tuples, the tick always comes first. A player is `players[].index`, `-1` means "nobody" (damage from the world, no assister, an unknown player). A round owns the events with ticks in `[startTick, startTick of the next round)`, so kills after `round_end` stay in their round; in the last round events after `endTick` are dropped (it is the end of the demo: players disconnect, "kills by the world"). The last kill at the `round_end` tick may be not visible in `hp`, because the last snapshot is not later than `endTick`.

Weapon names in events are the game's internal names (`ak47`, `hegrenade`, `world`); damage without a weapon, for example from the bomb explosion (attacker `-1`), has the name `unknown`. They get into the same `weapons` dictionary as the inventory (`AK-47`), but as separate entries.

| List | Tuple |
|---|---|
| `kills` | `[tick, killer, victim, assister, weapon, flags]`. Flags: 1 headshot, 2 through smoke, 4 wallbang, 8 no scope, 16 the killer is blind, 32 flash assist |
| `damage` | `[tick, attacker, victim, weapon, healthDmg, armorDmg, victimHpAfter]`. `healthDmg` is the raw game value, it may exceed the health left (for ADR it is capped by the victim's previous hp) |
| `blinds` | `[tick, thrower, victim, durationMs]` |

### bomb (stage 5)

| Field | Description |
|---|---|
| `plantTick`, `x`, `y`, `z`, `planter` | The plant: tick, position (tenths) by the planter's snapshot, player index. `null` if it was not planted. The tick may be later than the round's `endTick`: T can plant the bomb after they have already won, which is the case in round 3 of the test demo. The position is taken from the last snapshot of the round |
| `blowTime` | Game time of the planted bomb's explosion, milliseconds (`CPlantedC4.m_flC4Blow`). The bomb timer is `blowTime` minus `gameTimes[i]`. `null` if the bomb was not planted, and also if it was planted after the last snapshot of the round (there are no snapshots after the plant). In both demos of the project it is exactly 40 s after the plant |
| `endTick`, `endType`, `defuser` | `endType`: `"exploded"` or `"defused"`; `defuser` is the index of the player who defused it. `null` if the bomb did not last to its end (the round ended earlier) |
| `carrier` | Who holds the bomb before the plant: pairs `[i, player]`, player `-1` means the bomb is on the ground. There is an entry in the first snapshot and at every change. The carrier is a living player with the C4 in the inventory |
| `trackX`, `trackY`, `trackZ` | Bomb position in every snapshot from the start of the round to the plant (a prefix of `ticks`): the carrier's position or the place where it was dropped |
| `drops`, `pickups` | Drop and pickup events: `[tick, player, x, y, z]` (the player's position in the nearest snapshot) |

### grenades (stage 6)

List of grenades thrown in the round (the round is determined by `throwTick`, as for events), in ascending order of `throwTick`.

| Field | Description |
|---|---|
| `type` | `smoke`, `he`, `flash`, `fire`, `decoy`. Molotov and incendiary grenades are not told apart: both are `fire` and are drawn the same way |
| `thrower` | Player index |
| `throwTick` | The first tick the projectile exists |
| `endTick` | End of the flight: HE explosion, flash, smoke bloom, start of the fire. Without an event, the last tick the projectile was visible |
| `ticks`, `x`, `y`, `z` | Trajectory: a point for every tick from `throwTick` to `endTick` (the last point is always exactly `endTick`). So the bend after a hit on a wall or the floor is visible by itself, it is enough to join the points with segments. The indices do not match `Round::ticks` (its step is 4) |
| `area` | Only for smoke and fire: `{startTick, endTick, x, y, z}`. `endTick` is `null` if the effect did not end before the end of the round (the demo has no end event) |

There are no separate bounce events or points. CS2 demos have no bounce event, and the bend of the trajectory is recorded anyway: the tick step is 1 instead of 4 (the flight is short, 150 grenades give about 20 thousand points, 0.5 MB of 5 MB).

Sources: the flight comes from the per-frame projectile positions (a separate pass over the demo), the end of the flight and the smoke and fire areas come from the events `*_detonate`, `smokegrenade_expired`, `inferno_startburn`, `inferno_expire`.

### summary (stage 7a)

`rounds[].summary[p]` is the summary of player `p` for the round: `{kills, deaths, assists, damage, headshots, flashAssists, kast}`. It is counted from `events`, the rules are below.

## stats (stage 7a)

`stats.perPlayer[p]` holds the match totals of player `p` (index = `players[].index`):

| Field | Description |
|---|---|
| `rounds` | Rounds where the player had a side (someone who left does not count the rounds after that) |
| `kills`, `deaths`, `assists` | The score. A team kill (`teamKills`) and a suicide or a death from the world do not count as a kill, but the death counts |
| `damage` | Damage to enemies. Damage to teammates, to self and from the world does not count; it is capped by the health the victim had left (hp starts at 100 in every round and is taken from `victim hp after` of the previous hit) |
| `headshots`, `hsPercent` | Headshot kills and their share of the kills, per cent with one decimal |
| `adr` | `damage / rounds`, one decimal |
| `kastPercent` | Share of rounds with a Kill, an Assist, the player survived (no death in the round) or a Trade (a teammate killed the killer within 5 seconds of the death), one decimal |
| `flashAssists` | Flash assists: kills with flag 32, credited to the assister (enemies only) |
| `enemiesBlinded`, `enemyBlindMs` | How many times and for how many milliseconds the player blinded enemies (teammates and self do not count) |

The statistics do not depend on weapon names, so no name matching in `weapons` is needed for them.
