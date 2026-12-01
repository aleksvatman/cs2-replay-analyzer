//! Invariants on a real demo. Skipped when `samples/test_demo.dem` is absent (demos are not in git).

mod common;

use std::path::PathBuf;

fn demo() -> Option<PathBuf> {
    let p = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../samples/test_demo.dem");
    p.exists().then_some(p)
}

#[test]
fn snapshots_are_consistent() {
    let Some(path) = demo() else {
        eprintln!("skipped: no samples/test_demo.dem");
        return;
    };
    let m = parser_core::parse_file(&path, None).unwrap();
    assert_eq!(m.map, "de_mirage");
    assert_eq!(m.tick_rate, 64);
    assert_eq!(m.players.len(), 10);
    assert_eq!(m.rounds.len(), 10);
    assert!(!m.weapons.is_empty());

    for r in &m.rounds {
        let n = r.ticks.len();
        assert!(n > 1 && r.ticks.windows(2).all(|w| w[1] - w[0] == 4), "round {}", r.number);
        assert_eq!(r.tracks.len(), m.players.len());
        assert_eq!(r.teams.len(), m.players.len());
        for t in &r.tracks {
            for len in [t.x.len(), t.y.len(), t.z.len(), t.yaw.len(), t.pitch.len(), t.hp.len(), t.money.len()] {
                assert_eq!(len, n);
            }
            assert!(t.hp.iter().all(|h| (0..=100).contains(h)));
            assert!(t.yaw.iter().all(|a| (-1800..=1800).contains(a)));
            assert!(t.weapon.iter().all(|(i, w)| (*i as usize) < n && (*w as usize) < m.weapons.len()));
            assert!(t.inventory.iter().all(|c| (c.0 as usize) < n && c.3.iter().all(|&i| (i as usize) < m.weapons.len())));
        }
        // Sides: five on each team in every round of this 5v5 (the last round has a leaver).
        if r.number < 10 {
            assert_eq!(r.teams.iter().filter(|t| **t == Some(parser_core::models::Team::T)).count(), 5);
        }
    }
}

#[test]
fn events_and_bomb_are_consistent() {
    let Some(path) = demo() else { return };
    let m = parser_core::parse_file(&path, None).unwrap();
    let np = m.players.len() as u32;
    let mut kills = 0;
    for r in &m.rounds {
        let n = r.ticks.len();
        kills += r.events.kills.len();
        for k in &r.events.kills {
            assert!(k.0 >= r.start_tick && k.2 < np && k.1 < np as i32 && (k.4 as usize) < m.weapons.len());
        }
        assert!(r.events.kills.iter().all(|k| k.1 != k.2 as i32 || m.weapons[k.4 as usize] != "world"), "no world suicides");
        let b = &r.bomb;
        assert!(b.track_x.len() <= n && b.track_x.len() == b.track_y.len() && b.track_x.len() == b.track_z.len());
        assert!(b.carrier.iter().all(|c| (c.0 as usize) < n.max(1)));
        if let (Some(p), Some(e)) = (b.plant_tick, b.end_tick) {
            assert!(p < e);
            assert!(b.end_type.is_some());
        }
        assert_eq!(b.defuser.is_some(), b.end_type == Some(parser_core::models::BombEnd::Defused));
    }
    assert!(kills > 50);
    // Round 2 ends with a defuse, round 6 with an explosion (see round_end reasons 7 and 1).
    assert_eq!(m.rounds[1].bomb.end_type, Some(parser_core::models::BombEnd::Defused));
    assert_eq!(m.rounds[5].bomb.end_type, Some(parser_core::models::BombEnd::Exploded));
}

#[test]
fn grenades_match_the_demo_events() {
    use parser_core::models::GrenadeKind::*;
    let Some(path) = demo() else { return };
    let m = parser_core::parse_file(&path, None).unwrap();
    let all: Vec<_> = m.rounds.iter().flat_map(|r| r.grenades.iter()).collect();
    let count = |k| all.iter().filter(|g| g.kind == k).count();
    // Detonation event counts in this demo: 40 smokes, 48 flashes, 34 HE, 25 fires.
    assert_eq!((count(Smoke), count(Flash), count(He)), (40, 48, 34));
    assert_eq!(all.iter().filter(|g| g.area.is_some()).count(), 40 + 25);
    for g in &all {
        let n = g.ticks.len();
        assert!(n >= 2 && g.x.len() == n && g.y.len() == n && g.z.len() == n);
        assert_eq!(g.ticks[0], g.throw_tick);
        assert_eq!(*g.ticks.last().unwrap(), g.end_tick);
        assert!(g.ticks.windows(2).all(|w| w[1] > w[0]));
        // One point per tick: contiguous apart from at most a gap before the exact end point.
        assert!(g.ticks.windows(2).all(|w| w[1] - w[0] <= 3));
        if let Some(a) = &g.area {
            assert_eq!(a.start_tick, g.end_tick);
            assert!(a.end_tick.is_none_or(|e| e > a.start_tick));
        }
    }
}

#[test]
fn stats_are_consistent_with_events() {
    let Some(path) = demo() else { return };
    let m = parser_core::parse_file(&path, None).unwrap();
    let s = &m.stats.per_player;
    assert_eq!(s.len(), m.players.len());
    let kill_events: usize = m.rounds.iter().map(|r| r.events.kills.len()).sum();
    // No team kills or suicides in this demo, so every kill event is a kill and a death.
    assert_eq!(s.iter().map(|p| p.kills).sum::<u32>() as usize, kill_events);
    assert_eq!(s.iter().map(|p| p.deaths).sum::<u32>() as usize, kill_events);
    for (i, p) in s.iter().enumerate() {
        assert_eq!(p.player as usize, i);
        assert!(p.rounds >= 9 && p.rounds <= 10);
        assert!((0.0..=100.0).contains(&p.kast_percent) && (0.0..=100.0).contains(&p.hs_percent));
        assert!(p.headshots <= p.kills);
        // Totals equal the sum of the per-round summaries.
        let sum = |f: fn(&parser_core::models::PlayerRound) -> u32| m.rounds.iter().map(|r| f(&r.summary[i])).sum::<u32>();
        assert_eq!((sum(|x| x.kills), sum(|x| x.deaths), sum(|x| x.damage)), (p.kills, p.deaths, p.damage));
        assert!((p.adr - p.damage as f64 / p.rounds as f64).abs() < 0.06);
    }
}

#[test]
fn bad_input_is_an_error_not_a_panic() {
    assert!(parser_core::parse_bytes(b"", None).is_err());
    assert!(parser_core::parse_bytes(&[0u8; 4096], None).is_err());
    assert!(parser_core::parse_bytes(b"PBDEMS2\0 definitely not a demo", None).is_err()); // passes the magic, fails inside the core
    assert!(parser_core::parse_file(std::path::Path::new("/nonexistent/x.dem"), None).is_err());
    // A demo cut in the middle must not panic either (it may fail or return what was read).
    if let Some(path) = demo() {
        let data = std::fs::read(path).unwrap();
        let cut = &data[..data.len() / 3];
        let _ = parser_core::parse_bytes(cut, None); // Ok or Err, but returns
    }
}

#[test]
fn output_matches_the_reference_json() {
    use std::io::Read;
    let Some(path) = demo() else { return };
    let reference = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../samples/test_demo.expected.json.gz");
    let mut expected = String::new();
    flate2::read::GzDecoder::new(std::fs::File::open(reference).unwrap()).read_to_string(&mut expected).unwrap();

    let mut steps = Vec::new();
    let mut progress = |p: parser_core::Progress| steps.push(p);
    let m = parser_core::parse_file(&path, Some(&mut progress)).unwrap();
    let json = parser_core::to_json(&m).unwrap();
    // Regenerate with: cargo run --release -p parser-core --example parse -- samples/test_demo.dem samples/test_demo.expected.json.gz
    assert!(json == expected, "output differs from samples/test_demo.expected.json.gz (len {} vs {}); regenerate it if the change is intended", json.len(), expected.len());

    assert_eq!(steps.first().map(|p| p.percent), Some(0));
    assert_eq!(steps.last().map(|p| (p.stage, p.percent)), Some((parser_core::Stage::Done, 100)));
    assert!(steps.windows(2).all(|w| w[0].percent <= w[1].percent), "progress is monotonic");
    // The JSON parses back into the same model.
    let back: parser_core::Match = serde_json::from_str(&json).unwrap();
    assert_eq!(back.rounds.len(), m.rounds.len());
}

#[test]
fn every_reference_points_to_something() {
    let Some(path) = demo() else { return };
    let m = parser_core::parse_file(&path, None).unwrap();
    let np = m.players.len() as i32;
    let nw = m.weapons.len() as u32;
    let valid = |p: i32| (-1..np).contains(&p);
    for (i, r) in m.rounds.iter().enumerate() {
        let (lo, hi) = (r.start_tick, r.end_tick);
        // Post-round events (a plant after the round was already won) stay with their round.
        let next = m.rounds.get(i + 1).map_or(hi, |n| n.start_tick);
        for k in &r.events.kills {
            assert!(valid(k.1) && valid(k.3) && k.4 < nw && k.0 >= lo, "kill {k:?}");
        }
        for d in &r.events.damage {
            assert!(valid(d.1) && d.2 < np as u32 && d.3 < nw && d.6 <= 100 && d.0 >= lo, "damage {d:?}");
        }
        assert!(r.events.blinds.iter().all(|b| valid(b.1) && b.2 < np as u32 && b.0 >= lo));
        let b = &r.bomb;
        assert!(b.planter.is_none_or(|p| (p as i32) < np) && b.defuser.is_none_or(|p| (p as i32) < np));
        assert!(b.carrier.iter().all(|c| valid(c.1)));
        assert!(b.plant_tick.is_none_or(|t| t >= lo && t <= next.max(hi)), "plant {:?} round {}", b.plant_tick, r.number);
        for g in &r.grenades {
            assert!((g.thrower as i32) < np && g.throw_tick >= lo && g.throw_tick <= next.max(hi));
        }
        for t in &r.tracks {
            assert!(t.money.iter().all(|&x| (0..=65535).contains(&x)), "money");
            // Coordinates in tenths of a unit; CS2 maps are within +-32768 units.
            assert!(t.x.iter().chain(&t.y).chain(&t.z).all(|&c| c.abs() < 327_680), "position out of the map");
        }
    }
    // Names resolve to something in every weapon list.
    assert!(m.weapons.iter().all(|w| !w.is_empty()));
}

#[test]
fn shared_invariants_hold() {
    let Some(path) = demo() else { return };
    common::check_invariants(&parser_core::parse_file(&path, None).unwrap());
}

/// The in-game timer inputs of the sample demo, checked against values read independently from the
/// game rules (`m_fRoundStartTime`, `m_iRoundTime`) and the 40 s bomb timer.
#[test]
fn game_clock_matches_the_game_rules() {
    let Some(path) = demo() else {
        eprintln!("skipped: no samples/test_demo.dem");
        return;
    };
    let m = parser_core::parse_file(&path, None).unwrap();
    assert!(m.rounds.iter().all(|r| r.round_time == Some(115)), "every round is 115 s long");

    // Round 2: freeze ends at tick 10699 = snapshot (10699 - 9419) / 4 = 320, where the game rules say
    // `m_fRoundStartTime` = 236.921875 s and the game time is the same instant.
    let r2 = &m.rounds[1];
    assert_eq!((r2.start_tick, r2.freeze_end_tick), (9419, Some(10699)));
    assert_eq!((r2.game_times[320], r2.round_starts[320]), (236_922, 236_922));
    // Freeze time lasts 20 s of game time: 1280 ticks at 64 per second.
    assert_eq!(r2.round_starts[320] - r2.game_times[0], 20_000);

    // Round 1: planted at tick 8259 (snapshot (8259 - 67) / 4 = 2048), exploding 40 s after the plant.
    let r1 = &m.rounds[0];
    assert_eq!(r1.bomb.plant_tick, Some(8259));
    assert_eq!(r1.bomb.blow_time, Some(r1.game_times[2048] + 40_000));
}


#[test]
fn reserve_ammo_is_the_games_own_count() {
    let Some(path) = demo() else {
        eprintln!("skipped: no samples/test_demo.dem");
        return;
    };
    let m = parser_core::parse_file(&path, None).unwrap();
    // Pistol round: everybody holds the starting pistol with a full magazine and the game's own
    // spare ammunition (P2000 13/52, Glock-18 20/120). The values come from the game, not from us.
    let r1 = &m.rounds[0];
    let mut seen = 0;
    for t in &r1.tracks {
        let Some(&(_, w)) = t.weapon.first() else { continue };
        match m.weapons[w as usize].as_str() {
            "P2000" => assert_eq!((t.clip[0], t.reserve[0]), (13, 52)),
            "Glock-18" => assert_eq!((t.clip[0], t.reserve[0]), (20, 120)),
            _ => continue,
        }
        seen += 1;
    }
    assert_eq!(seen, 9, "nine of ten players start with a pistol in hand (the tenth carries the bomb)");

    // A rifle's spare ammunition never exceeds the game's 90 and reaches it at full supply (the value
    // used to flip to the other element of the array, giving 0 and 1).
    let (mut max_ak, mut ak_snapshots) = (0, 0);
    for r in &m.rounds {
        for t in &r.tracks {
            for (i, &c) in t.clip.iter().enumerate() {
                let w = t.weapon.iter().rev().find(|(s, _)| *s as usize <= i).map(|&(_, w)| m.weapons[w as usize].as_str());
                if w == Some("AK-47") && c > 0 {
                    max_ak = max_ak.max(t.reserve[i]);
                    ak_snapshots += 1;
                    assert!(t.reserve[i] > 1, "AK-47 reserve {} looks like the other array element", t.reserve[i]);
                }
            }
        }
    }
    assert_eq!(max_ak, 90);
    assert!(ak_snapshots > 100);
}
