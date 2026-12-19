# Plan IV: map and round screens, English, loading state

Written 2026-12-19 after plan III (`docs/archive/drawing-plan.md`) was closed. Out of scope: team names and logos, the round results strip, sorting by column, any change in `parser-core`, `server` or the JSON format.

## 1. Owner's decisions

- Teams are labelled by side: "Started as T" / "Started as CT" on the map screen, "T" / "CT" on the round screen. Demos parsed so far carry no team names, the parser is not changed.
- The score is not touched: `MatchModel.score` (rounds won by side, T : CT) and the places that show it stay as they are.
- Everything is translated into English: interface, comments and tests of `ios-app`, documents.
- A loading indicator is shown both at launch and while a match is being opened.
- The round list on the map screen is not changed (except for the language).

## 2. Scoreboard

One row per player, two tables in team colours. Map screen: `Op. duels`, `2+ kills`, `KAST`, `1vsX`, `K (hs)`, `A (f)`, `D (t)`, `ADR`. Round screen: the same without `2+ kills`, KAST is a check mark, `DMG` instead of `ADR`. When the columns do not fit (Split View), only KAST, K, A, D and ADR/DMG stay; in the narrowest window the numbers in brackets go too. Players are sorted by kills, then by damage.

K, A, D, headshots, flash assists, KAST, ADR and damage come from `stats.perPlayer` and `round.summary`. The rest is counted in the app from `events.kills`, so it works for matches that are already cached:

- **Op. duels**: the first kill of an enemy in the round, won by the killer and lost by the victim. Team kills and world deaths are skipped.
- **2+ kills**: rounds with two or more kills.
- **1vsX**: the player was the last one alive in the team against one or more enemies and the team won the round. X is the number of enemies alive at that moment.
- **D (t)**: deaths avenged by a teammate within 5 seconds, the same rule as for KAST in `parser-core/src/stats.rs`.

A player's team on the map screen is the side in the first round. Someone who joins later belongs to the team of the teammates of that round, even after the sides were swapped.

## 3. Stages

One stage is one branch and one PR; push, PR and merge only after the owner's "yes". Test rules: `docs/archive/next-plan.md`, section 7.

- **U1. English interface** (`feature/english-ui`). Done.
- **U2. Team scoreboard** (`feature/team-scoreboard`). Done.
- **U3. Loading state** (`feature/loading-state`). Done.
- **U4. Comments and tests of `ios-app` in English** (`chore/english-code`). Done.
- **U5. Documents in English** (`docs/english`). Done.
