//! Cancelling a parse (`CancelToken`, `ParseError::Cancelled`, the checks in the vendored
//! demoparser2 frame loops).
//!
//! Skipped without `samples/test_demo.dem` (demos are not in git). Run with `--release`: the
//! demoparser2 core is very slow in debug.
//!
//! What each test is meant to catch (the "mutant" is the bug it must fail on):
//! - progress-driven tests: the token is cancelled at a known step boundary, so which stages were
//!   still reported shows *where* the parse stopped; mutants: no check in a pass loop / in the
//!   assembly steps (the parse then runs on and reports a later stage or finishes).
//! - `first_pass_loop_*` / `second_pass_loop_*`: the two vendored loops one by one; mutant: the
//!   check removed from that loop.
//! - `cancel_from_another_thread_*`: stops *inside* a pass, in time; mutant: checks only at pass
//!   starts (the parse would then run the whole second pass first).
//! - `uncancelled_token_*`/`a_fresh_token_*`: a token that is never cancelled must not change the
//!   result (mutant: flag read inverted or leaking between parses).

use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::sync::Arc;
use std::time::{Duration, Instant};

use ahash::AHashMap;
use parser::first_pass::parser_settings::{FirstPassParser, ParserInputs};
use parser::first_pass::read_bits::DemoParserError;
use parser::second_pass::parser_settings::{create_huffman_lookup_table, SecondPassParser};
use parser_core::{CancelToken, ParseError, Progress, Stage};

fn demo() -> Option<PathBuf> {
    let p = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../samples/test_demo.dem");
    p.exists().then_some(p)
}

macro_rules! demo_or_skip {
    () => {
        match demo() {
            Some(p) => p,
            None => {
                eprintln!("skipped: no samples/test_demo.dem");
                return;
            }
        }
    };
}

fn is_cancelled<T: std::fmt::Debug>(r: &Result<T, ParseError>) -> bool {
    matches!(r, Err(ParseError::Cancelled))
}

/// Parses with a progress callback that cancels `token` the moment `trigger` is reported;
/// returns the result and every stage reported (including the trigger).
fn parse_cancelling_at(
    path: &std::path::Path,
    trigger: Stage,
) -> (Result<parser_core::Match, ParseError>, Vec<Stage>) {
    let token = CancelToken::new();
    let mut stages = Vec::new();
    let mut on_progress = |p: Progress| {
        stages.push(p.stage);
        if p.stage == trigger {
            token.cancel();
        }
    };
    let result = parser_core::parse_file_cancellable(path, Some(&mut on_progress), Some(&token));
    (result, stages)
}

// ---- the token itself -------------------------------------------------------------------------

#[test]
fn a_new_token_is_not_cancelled_and_clones_share_the_flag() {
    let a = CancelToken::new();
    let b = a.clone();
    assert!(!a.is_cancelled() && !b.is_cancelled());
    b.cancel();
    assert!(a.is_cancelled(), "cancelling a clone must be visible through the original");
    a.cancel(); // idempotent
    assert!(a.is_cancelled());
}

#[test]
fn separate_tokens_do_not_affect_each_other() {
    let a = CancelToken::new();
    let b = CancelToken::new();
    a.cancel();
    assert!(!b.is_cancelled());
}

#[test]
fn cancelled_is_not_reported_as_a_demo_error_and_has_its_own_message() {
    let e = ParseError::Cancelled;
    assert_eq!(e.to_string(), "parse cancelled");
    assert!(!matches!(e, ParseError::Demo(_)));
}

// ---- API level: where does the parse stop ------------------------------------------------------

#[test]
fn a_token_cancelled_before_the_call_returns_cancelled_without_any_progress() {
    let path = demo_or_skip!();
    let token = CancelToken::new();
    token.cancel();
    let mut reported = 0;
    let mut on_progress = |_p: Progress| reported += 1;

    let started = Instant::now();
    let result = parser_core::parse_file_cancellable(&path, Some(&mut on_progress), Some(&token));

    assert!(is_cancelled(&result), "got {result:?}");
    assert_eq!(reported, 0, "nothing may start once cancelled");
    assert!(started.elapsed() < Duration::from_secs(1), "must return at once");
}

#[test]
fn cancelling_when_the_player_pass_starts_stops_it_inside_that_pass() {
    let path = demo_or_skip!();
    let (result, stages) = parse_cancelling_at(&path, Stage::Players);
    assert!(is_cancelled(&result), "got {result:?}");
    // Pass 2 ran its loop, saw the flag and aborted: the next stage was never reached.
    assert_eq!(stages, vec![Stage::Events, Stage::Players]);
}

#[test]
fn cancelling_when_the_grenade_pass_starts_stops_it_inside_that_pass() {
    let path = demo_or_skip!();
    let (result, stages) = parse_cancelling_at(&path, Stage::Grenades);
    assert!(is_cancelled(&result), "got {result:?}");
    assert_eq!(stages, vec![Stage::Events, Stage::Players, Stage::Grenades]);
}

#[test]
fn cancelling_at_the_start_of_assembly_stops_before_the_result_is_built() {
    let path = demo_or_skip!();
    let (result, stages) = parse_cancelling_at(&path, Stage::Assemble);
    assert!(is_cancelled(&result), "got {result:?}");
    assert_eq!(
        stages,
        vec![Stage::Events, Stage::Players, Stage::Grenades, Stage::Assemble],
        "Done must not be reported for a cancelled parse"
    );
}

#[test]
fn a_cancel_after_the_parse_finished_changes_nothing() {
    let path = demo_or_skip!();
    let token = CancelToken::new();
    let m = parser_core::parse_file_cancellable(&path, None, Some(&token)).expect("parse");
    token.cancel(); // too late: the result is already complete and owned by us
    assert_eq!(m.rounds.len(), 10);
}

#[test]
fn uncancelled_token_does_not_change_the_result() {
    let path = demo_or_skip!();
    let plain = parser_core::to_json(&parser_core::parse_file(&path, None).unwrap()).unwrap();
    let token = CancelToken::new();
    let with_token =
        parser_core::to_json(&parser_core::parse_file_cancellable(&path, None, Some(&token)).unwrap()).unwrap();
    assert_eq!(plain, with_token, "a token nobody cancels must be transparent (byte-identical JSON)");
}

#[test]
fn a_fresh_token_works_after_a_cancelled_parse() {
    let path = demo_or_skip!();
    let (cancelled, _) = parse_cancelling_at(&path, Stage::Players);
    assert!(is_cancelled(&cancelled));

    // No state may leak from the aborted run into the next one (thread-locals, statics).
    let token = CancelToken::new();
    let m = parser_core::parse_file_cancellable(&path, None, Some(&token)).expect("parse after cancel");
    let expected = parser_core::to_json(&parser_core::parse_file(&path, None).unwrap()).unwrap();
    assert_eq!(parser_core::to_json(&m).unwrap(), expected);
}

#[test]
fn a_token_stays_cancelled_for_later_calls() {
    let path = demo_or_skip!();
    let token = CancelToken::new();
    token.cancel();
    assert!(is_cancelled(&parser_core::parse_file_cancellable(&path, None, Some(&token))));
    assert!(is_cancelled(&parser_core::parse_file_cancellable(&path, None, Some(&token))));
}

#[test]
fn bad_input_is_still_a_demo_error_not_cancelled() {
    let token = CancelToken::new();
    let r = parser_core::parse_bytes_cancellable(b"not a demo", None, Some(&token));
    assert!(matches!(r, Err(ParseError::Demo(_))), "got {r:?}");
}

// ---- API level: cancelling from another thread, mid-pass ---------------------------------------

#[test]
fn cancel_from_another_thread_stops_inside_a_pass_in_time() {
    let path = demo_or_skip!();

    // Baseline: when each pass starts in an uninterrupted parse on this machine and profile.
    let mut at: Vec<(Stage, Duration)> = Vec::new();
    let started = Instant::now();
    let mut mark = |p: Progress| {
        at.push((p.stage, started.elapsed()));
    };
    parser_core::parse_file_cancellable(&path, Some(&mut mark), None).expect("baseline parse");
    let when = |stage: Stage| at.iter().find(|(s, _)| *s == stage).expect("stage reported").1;
    let (players_at, grenades_at) = (when(Stage::Players), when(Stage::Grenades));
    let pass_two = grenades_at - players_at;

    // A watcher thread cancels 10% of a pass after the player pass (pass 2) began. A parse that
    // checks the flag inside the passes ends right after that; one that only noticed it at the
    // start of the next pass would run on to `grenades_at` first.
    let token = CancelToken::new();
    let (tx, rx) = mpsc::channel::<()>();
    let watcher = {
        let token = token.clone();
        std::thread::spawn(move || {
            if rx.recv().is_ok() {
                std::thread::sleep(pass_two / 10);
                token.cancel();
            }
        })
    };
    let mut on_progress = |p: Progress| {
        if p.stage == Stage::Players {
            let _ = tx.send(());
        }
    };

    let started = Instant::now();
    let result = parser_core::parse_file_cancellable(&path, Some(&mut on_progress), Some(&token));
    let elapsed = started.elapsed();
    drop(tx);
    watcher.join().unwrap();

    assert!(is_cancelled(&result), "got {result:?}");
    let limit = players_at + pass_two / 2;
    assert!(
        elapsed < limit,
        "cancelled parse took {elapsed:?}; pass 2 starts at {players_at:?} and lasts {pass_two:?}, \
         so cancelling 10% into it must end before {limit:?}: the flag is not checked inside the pass"
    );
}

// ---- the vendored demoparser2 loops, one by one -------------------------------------------------

fn inputs(huf: &Vec<(u8, u8)>, cancel: Option<Arc<AtomicBool>>) -> ParserInputs<'_> {
    ParserInputs {
        real_name_to_og_name: AHashMap::default(),
        wanted_players: vec![],
        wanted_player_props: vec![],
        wanted_other_props: vec![],
        wanted_prop_states: AHashMap::default(),
        wanted_ticks: vec![],
        wanted_events: vec!["round_end".to_string()],
        parse_ents: true,
        parse_projectiles: false,
        parse_grenades: false,
        parse_weapons: false,
        only_header: false,
        only_convars: false,
        huffman_lookup_table: huf,
        order_by_steamid: false,
        list_props: false,
        fallback_bytes: None,
        cancel,
    }
}

#[test]
fn first_pass_loop_stops_when_the_flag_is_set_and_runs_when_it_is_not() {
    let path = demo_or_skip!();
    let data = std::fs::read(path).unwrap();
    let huf = create_huffman_lookup_table();

    let flag = Arc::new(AtomicBool::new(false));
    let settings = inputs(&huf, Some(flag.clone()));
    let mut control = FirstPassParser::new(&settings);
    assert!(control.parse_demo(&data, false).is_ok(), "control: an unset flag must not stop the first pass");

    flag.store(true, Ordering::Relaxed);
    let settings = inputs(&huf, Some(flag));
    let mut parser = FirstPassParser::new(&settings);
    let r = parser.parse_demo(&data, false);
    assert_eq!(r.err(), Some(DemoParserError::Cancelled));
}

#[test]
fn second_pass_loop_stops_when_the_flag_is_set_and_runs_when_it_is_not() {
    let path = demo_or_skip!();
    let data = std::fs::read(path).unwrap();
    let huf = create_huffman_lookup_table();

    // The first pass runs with the flag unset so that only the second pass sees it set.
    let flag = Arc::new(AtomicBool::new(false));
    let settings = inputs(&huf, Some(flag.clone()));
    let mut first = FirstPassParser::new(&settings);
    let output = first.parse_demo(&data, false).expect("first pass");

    let mut control = SecondPassParser::new(output.clone(), 16, true, None).expect("second pass parser");
    assert!(control.start(&data).is_ok(), "control: an unset flag must not stop the second pass");

    flag.store(true, Ordering::Relaxed);
    let mut stopped = SecondPassParser::new(output, 16, true, None).expect("second pass parser");
    assert_eq!(stopped.start(&data).err(), Some(DemoParserError::Cancelled));
}

#[test]
fn no_flag_means_no_cancellation_in_the_vendored_loops() {
    let path = demo_or_skip!();
    let data = std::fs::read(path).unwrap();
    let huf = create_huffman_lookup_table();
    let settings = inputs(&huf, None);
    let mut parser = FirstPassParser::new(&settings);
    assert!(parser.parse_demo(&data, false).is_ok());
}
