//! JSON contract. Stage 2 defines the top level; rounds are filled in later stages.

use serde::{Deserialize, Serialize};

pub const SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Team {
    T,
    CT,
}

impl Team {
    /// Source 2 team numbers: 2 = T, 3 = CT. Others (spectator/unassigned) -> None.
    pub fn from_team_num(n: i32) -> Option<Team> {
        match n {
            2 => Some(Team::T),
            3 => Some(Team::CT),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Player {
    /// Index used by every other part of the file (thrower, killer, per-round arrays).
    pub index: u32,
    pub steam_id: u64,
    pub name: String,
    /// Side at the end of the match. Sides swap at halftime, so the side in a given
    /// round is stored per round, not here.
    pub final_team: Option<Team>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Match {
    pub schema_version: u32,
    pub map: String,
    pub tick_rate: u32,
    pub players: Vec<Player>,
    /// Weapon id -> name. Filled in stage 4.
    pub weapons: Vec<String>,
    pub rounds: Vec<Round>,
    /// Match statistics per player (index = `Player::index`).
    pub stats: Stats,
}

/// One round. Per-tick data (snapshots, grenades, bomb, events) is added in later stages.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Round {
    /// 1-based, in play order (overtime included).
    pub number: u32,
    pub start_tick: i32,
    /// End of the freeze time; absent when the round ended before it (e.g. surrender).
    pub freeze_end_tick: Option<i32>,
    pub end_tick: i32,
    pub winner: Option<Team>,
    /// Snapshot ticks: `start_tick`, +4, +8, ... up to `end_tick`. Every per-player array
    /// below has exactly this length (weapon/inventory are change lists instead).
    pub ticks: Vec<i32>,
    /// The demo's game time at each snapshot, milliseconds (`game_time`, same length as `ticks`).
    /// Not a straight function of the tick: pauses and timeouts stop it.
    pub game_times: Vec<i32>,
    /// `m_fRoundStartTime` at each snapshot, milliseconds of game time (same length as `ticks`):
    /// the moment the live phase starts. During freeze time the in-game timer counts down to it.
    pub round_starts: Vec<i32>,
    /// Length of the live phase in seconds (`m_iRoundTime`, 115 in competitive).
    pub round_time: Option<i32>,
    /// Side of each player in this round, indexed by `Player::index`.
    pub teams: Vec<Option<Team>>,
    /// Per-player data, indexed by `Player::index`.
    pub tracks: Vec<PlayerTrack>,
    pub events: RoundEvents,
    pub bomb: Bomb,
    /// Grenades thrown in this round (by `throw_tick`), see `Grenade`.
    pub grenades: Vec<Grenade>,
    /// Per-player round summary, indexed by `Player::index`.
    pub summary: Vec<PlayerRound>,
    /// Raw `round_end` reason from the game (1 bomb exploded, 7 defused, 8 CTs
    /// eliminated, 9 Ts eliminated, 18 CT surrender, ...). Unknown values pass through.
    pub reason: i32,
}

/// Snapshot data of one player in one round. All arrays are indexed like `Round::ticks`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct PlayerTrack {
    /// Position in tenths of a game unit. Dead players keep their last known position.
    pub x: Vec<i32>,
    pub y: Vec<i32>,
    pub z: Vec<i32>,
    /// Tenths of a degree: yaw -1800..=1800, pitch -900..=900.
    pub yaw: Vec<i32>,
    pub pitch: Vec<i32>,
    /// 0..=100, 0 means dead.
    pub hp: Vec<i32>,
    /// Active weapon changes: `[snapshot index, weapon id]`; ids index `Match::weapons`.
    pub weapon: Vec<(u32, u32)>,
    /// Money at each snapshot.
    pub money: Vec<i32>,
    /// Rounds in the magazine / spare rounds of the active weapon at each snapshot, as the game
    /// reports them (`m_iClip1`, `m_pReserveAmmo`). -1 when unknown or dead; knives and grenades
    /// report values that are not ammunition (clip 0; reserve 0 or 1), show them for guns only.
    pub clip: Vec<i32>,
    pub reserve: Vec<i32>,
    /// Inventory changes, see `InventoryChange`.
    pub inventory: Vec<InventoryChange>,
    /// Money spent during the buy phase (`cash_spent_this_round` at the end of freeze time).
    pub spent: i32,
}

/// `[snapshot index, armor, flags, [item ids]]`. flags: bit 0 = helmet, bit 1 = defuser.
/// Item ids index `Match::weapons`. Recorded on the first snapshot and whenever it changes.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InventoryChange(pub u32, pub i32, pub u8, pub Vec<u32>);

/// Short event lists of one round. A round covers `[start_tick, next round's start_tick)`,
/// so events after `round_end` (e.g. post-round kills) stay with their round.
/// Player fields are `Player::index`, or -1 for "none" (world damage, no assister).
/// Weapon ids index `Match::weapons`; event weapons use the game's internal names
/// (`ak47`, `hegrenade`) which differ from inventory names (`AK-47`).
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RoundEvents {
    pub kills: Vec<Kill>,
    pub damage: Vec<Damage>,
    pub blinds: Vec<Blind>,
}

/// `[tick, killer, victim, assister, weapon, flags]`. flags: 1 headshot, 2 through smoke,
/// 4 wallbang, 8 no-scope, 16 attacker blind, 32 flash assist.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Kill(pub i32, pub i32, pub u32, pub i32, pub u32, pub u8);

pub const KILL_HEADSHOT: u8 = 1;
pub const KILL_THROUGH_SMOKE: u8 = 2;
pub const KILL_WALLBANG: u8 = 4;
pub const KILL_NO_SCOPE: u8 = 8;
pub const KILL_ATTACKER_BLIND: u8 = 16;
pub const KILL_FLASH_ASSIST: u8 = 32;

/// `[tick, attacker, victim, weapon, health damage, armor damage, victim hp after]`.
/// Health damage is the raw game value (may exceed the victim's remaining hp).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Damage(pub i32, pub i32, pub u32, pub u32, pub u32, pub u32, pub u32);

/// `[tick, thrower, victim, blind duration in ms]`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Blind(pub i32, pub i32, pub u32, pub u32);

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum BombEnd {
    Exploded,
    Defused,
}

/// Position (tenths of a unit) of an object at a tick.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BombSpot(pub i32, pub u32, pub i32, pub i32, pub i32);

/// Bomb of one round. Plant/end fields are `null` when it never happened.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Bomb {
    pub plant_tick: Option<i32>,
    pub x: Option<i32>,
    pub y: Option<i32>,
    pub z: Option<i32>,
    pub planter: Option<u32>,
    pub end_tick: Option<i32>,
    pub end_type: Option<BombEnd>,
    pub defuser: Option<u32>,
    /// Game time (milliseconds) at which the planted bomb explodes (`m_flC4Blow`). The in-game
    /// bomb timer is this minus `Round::game_times`. `null` if the bomb was never planted.
    pub blow_time: Option<i32>,
    /// Who holds the bomb before the plant: `[snapshot index, player index]`, player -1 = lying
    /// on the ground. Recorded on the first snapshot and on every change.
    pub carrier: Vec<(u32, i32)>,
    /// Bomb position at each snapshot from the round start until the plant (a prefix of
    /// `Round::ticks`): the carrier's position, or where it was dropped.
    pub track_x: Vec<i32>,
    pub track_y: Vec<i32>,
    pub track_z: Vec<i32>,
    /// `[tick, player, x, y, z]`: where the bomb was dropped and where it was picked up.
    pub drops: Vec<BombSpot>,
    pub pickups: Vec<BombSpot>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum GrenadeKind {
    Smoke,
    He,
    Flash,
    /// Molotov and incendiary grenade (one class in the demo, drawn the same).
    Fire,
    Decoy,
}

/// What a smoke or fire leaves on the ground.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Area {
    pub start_tick: i32,
    /// `null` if the demo ends (or the round resets) before the effect expires.
    pub end_tick: Option<i32>,
    pub x: i32,
    pub y: i32,
    pub z: i32,
}

/// One thrown grenade. The trajectory has a point on every tick from `throw_tick` to `end_tick`
/// (flights are short), so direction changes after hitting a wall or the floor are exact and
/// drawing straight segments between points is enough. `ticks` is not aligned with `Round::ticks`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Grenade {
    #[serde(rename = "type")]
    pub kind: GrenadeKind,
    /// `Player::index` of the thrower.
    pub thrower: u32,
    pub throw_tick: i32,
    /// End of the flight: HE/flash detonation, smoke bloom, fire start. Without a matching
    /// detonation event it is the last tick the grenade was seen.
    pub end_tick: i32,
    pub ticks: Vec<i32>,
    pub x: Vec<i32>,
    pub y: Vec<i32>,
    pub z: Vec<i32>,
    /// Smoke cloud / fire area; `null` for HE, flash and decoy.
    pub area: Option<Area>,
}

/// What one player did in one round. Counts follow the usual scoreboard rules: kills of
/// teammates and suicides are not kills; damage counts only enemies and is capped at the
/// victim's remaining health.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayerRound {
    pub kills: u32,
    pub deaths: u32,
    pub assists: u32,
    pub damage: u32,
    pub headshots: u32,
    pub flash_assists: u32,
    /// Kill, Assist, Survived or Traded (a teammate killed the killer within 5 seconds).
    pub kast: bool,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Stats {
    pub per_player: Vec<PlayerStats>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayerStats {
    pub player: u32,
    /// Rounds in which the player had a side (was in the match).
    pub rounds: u32,
    pub kills: u32,
    pub deaths: u32,
    pub assists: u32,
    pub team_kills: u32,
    pub damage: u32,
    pub headshots: u32,
    /// Headshot kills / kills, percent with one decimal (0 without kills).
    pub hs_percent: f64,
    /// Average damage per round, one decimal.
    pub adr: f64,
    /// Percent of rounds with a Kill, Assist, Survival or Trade, one decimal.
    pub kast_percent: f64,
    pub flash_assists: u32,
    pub enemies_blinded: u32,
    /// Total time enemies were blinded by this player's flashes, milliseconds.
    pub enemy_blind_ms: u64,
}
