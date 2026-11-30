//! Exercises the C interface on the host (not cross-compiled): the FFI plumbing (path
//! marshaling, progress callback, error strings) is target-independent, so testing it here is
//! equivalent to testing it on-device and much faster to run. The cross-compile itself (the
//! actual iOS-specific risk) is checked separately by building this crate for
//! `aarch64-apple-ios`/`aarch64-apple-ios-sim` (see `build-xcframework.sh`).
//!
//! Like `parser-core`'s own tests, the real-demo cases are skipped without
//! `samples/test_demo.dem` (demos are not committed to git).

use std::ffi::{c_void, CStr, CString};
use std::io::Read;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU32, Ordering};

use flate2::read::GzDecoder;
use ios_bridge::{
    cs2_bridge_version, cs2_cancel_token_cancel, cs2_cancel_token_free, cs2_cancel_token_new, cs2_last_error,
    cs2_parse_file, cs2_string_free, Cs2CancelToken,
};

fn sample_demo_path() -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("samples")
        .join("test_demo.dem");
    path.exists().then_some(path)
}

fn take_last_error() -> Option<String> {
    unsafe {
        let ptr = cs2_last_error();
        if ptr.is_null() {
            return None;
        }
        let message = CStr::from_ptr(ptr).to_string_lossy().into_owned();
        cs2_string_free(ptr);
        Some(message)
    }
}

extern "C" fn count_progress_calls(_stage: u32, _percent: u32, user_data: *mut c_void) {
    let counter = unsafe { &*(user_data as *const AtomicU32) };
    counter.fetch_add(1, Ordering::SeqCst);
}

#[test]
fn parses_the_sample_demo_and_reports_progress() {
    let Some(demo_path) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let out_dir = std::env::temp_dir().join(format!("ios-bridge-test-{}", std::process::id()));
    std::fs::create_dir_all(&out_dir).unwrap();
    let out_path = out_dir.join("out.json.gz");

    let demo_c = CString::new(demo_path.to_str().unwrap()).unwrap();
    let out_c = CString::new(out_path.to_str().unwrap()).unwrap();
    let progress_calls = AtomicU32::new(0);

    let status = unsafe {
        cs2_parse_file(
            demo_c.as_ptr(),
            out_c.as_ptr(),
            Some(count_progress_calls),
            &progress_calls as *const AtomicU32 as *mut c_void,
            std::ptr::null(),
        )
    };

    assert_eq!(status, 0, "cs2_parse_file failed: {:?}", take_last_error());
    assert!(
        progress_calls.load(Ordering::SeqCst) > 0,
        "progress callback was never called"
    );

    let mut gz = GzDecoder::new(std::fs::File::open(&out_path).unwrap());
    let mut json = String::new();
    gz.read_to_string(&mut json).unwrap();
    let value: serde_json::Value = serde_json::from_str(&json).unwrap();
    assert!(value.get("schemaVersion").is_some());
    assert!(value.get("rounds").is_some());

    std::fs::remove_dir_all(&out_dir).ok();
}

#[test]
fn invalid_path_reports_an_error_without_panicking() {
    let missing = CString::new("/no/such/demo.dem").unwrap();
    let out_path = std::env::temp_dir().join(format!(
        "ios-bridge-test-missing-{}.json.gz",
        std::process::id()
    ));
    let out_c = CString::new(out_path.to_str().unwrap()).unwrap();

    let status =
        unsafe { cs2_parse_file(missing.as_ptr(), out_c.as_ptr(), None, std::ptr::null_mut(), std::ptr::null()) };

    assert_ne!(status, 0);
    let message = take_last_error();
    assert!(message.is_some(), "expected cs2_last_error to be set");
}

#[test]
fn null_path_is_an_invalid_argument_not_a_crash() {
    let out_path = std::env::temp_dir().join(format!(
        "ios-bridge-test-null-{}.json.gz",
        std::process::id()
    ));
    let out_c = CString::new(out_path.to_str().unwrap()).unwrap();

    let status =
        unsafe { cs2_parse_file(std::ptr::null(), out_c.as_ptr(), None, std::ptr::null_mut(), std::ptr::null()) };

    assert_eq!(status, 1, "expected Cs2Status::InvalidArgument (1)");
    assert!(take_last_error().is_some());
}

#[test]
fn bridge_version_matches_cargo_toml() {
    let version = unsafe { CStr::from_ptr(cs2_bridge_version()) }.to_str().unwrap();
    assert_eq!(version, env!("CARGO_PKG_VERSION"));
}

// ---- cancellation ---------------------------------------------------------------------------------
//
// `Cs2Status::Cancelled` is 5. Real-demo cases are skipped without `samples/test_demo.dem`; run
// with `--release` (the demoparser2 core is very slow in debug).

const CANCELLED: i32 = 5;
// `Cs2Stage` values reported to the callback.
const STAGE_PLAYERS: u32 = 1;
const STAGE_DONE: u32 = 4;

/// What a progress callback needs to cancel at a chosen stage and record what it saw.
struct CancelAt {
    token: *const Cs2CancelToken,
    trigger: u32,
    stages: std::sync::Mutex<Vec<u32>>,
}

extern "C" fn record_and_cancel_at(stage: u32, _percent: u32, user_data: *mut c_void) {
    let state = unsafe { &*(user_data as *const CancelAt) };
    state.stages.lock().unwrap().push(stage);
    if stage == state.trigger {
        unsafe { cs2_cancel_token_cancel(state.token) };
    }
}

fn temp_out(name: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("ios-bridge-cancel-{}-{name}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    dir.join("out.json.gz")
}

fn parse_with_token(demo: &std::path::Path, out: &std::path::Path, token: *const Cs2CancelToken) -> i32 {
    let demo_c = CString::new(demo.to_str().unwrap()).unwrap();
    let out_c = CString::new(out.to_str().unwrap()).unwrap();
    unsafe { cs2_parse_file(demo_c.as_ptr(), out_c.as_ptr(), None, std::ptr::null_mut(), token) }
}

/// Parses cancelling at `trigger`; returns (status, stages the callback saw).
fn parse_cancelling_at(demo: &std::path::Path, out: &std::path::Path, trigger: u32) -> (i32, Vec<u32>) {
    let token = cs2_cancel_token_new();
    let state = CancelAt { token, trigger, stages: Default::default() };
    let demo_c = CString::new(demo.to_str().unwrap()).unwrap();
    let out_c = CString::new(out.to_str().unwrap()).unwrap();
    let status = unsafe {
        cs2_parse_file(
            demo_c.as_ptr(),
            out_c.as_ptr(),
            Some(record_and_cancel_at),
            &state as *const CancelAt as *mut c_void,
            token,
        )
    };
    unsafe { cs2_cancel_token_free(token) };
    (status, state.stages.into_inner().unwrap())
}

#[test]
fn token_functions_accept_null_and_a_token_can_be_cancelled_and_freed() {
    unsafe {
        // Null is a no-op for both, not a crash.
        cs2_cancel_token_cancel(std::ptr::null());
        cs2_cancel_token_free(std::ptr::null_mut());

        let token = cs2_cancel_token_new();
        assert!(!token.is_null());
        cs2_cancel_token_cancel(token);
        cs2_cancel_token_cancel(token); // repeated cancel is fine
        cs2_cancel_token_free(token);
    }
}

#[test]
fn a_token_cancelled_before_the_call_returns_cancelled_and_writes_nothing() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let out = temp_out("pre");
    let token = cs2_cancel_token_new();
    unsafe { cs2_cancel_token_cancel(token) };

    let started = std::time::Instant::now();
    let status = parse_with_token(&demo, &out, token);
    unsafe { cs2_cancel_token_free(token) };

    assert_eq!(status, CANCELLED);
    assert!(started.elapsed() < std::time::Duration::from_secs(1), "must return at once");
    assert!(!out.exists(), "a cancelled call must not create the output file");
    let message = take_last_error().expect("cs2_last_error must describe the cancellation");
    assert!(message.contains("cancel"), "message was {message:?}");
}

#[test]
fn cancelling_during_a_pass_stops_the_parse_and_writes_nothing() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let out = temp_out("mid");

    let (status, stages) = parse_cancelling_at(&demo, &out, STAGE_PLAYERS);

    assert_eq!(status, CANCELLED, "last error: {:?}", take_last_error());
    assert_eq!(stages, vec![0, STAGE_PLAYERS], "the parse must stop inside the player pass");
    assert!(!out.exists());
}

#[test]
fn cancelling_right_as_the_parse_finishes_still_writes_nothing() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let out = temp_out("done");

    // `Done` is the last callback: the parse itself has succeeded by then, only the output is left.
    let (status, stages) = parse_cancelling_at(&demo, &out, STAGE_DONE);

    assert_eq!(status, CANCELLED, "last error: {:?}", take_last_error());
    assert_eq!(stages.last(), Some(&STAGE_DONE));
    assert!(!out.exists(), "cancellation requested before the output is created must be honoured");
}

#[test]
fn a_cancelled_call_leaves_an_existing_output_file_untouched() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let out = temp_out("existing");
    std::fs::write(&out, b"previous result").unwrap();

    let (status, _) = parse_cancelling_at(&demo, &out, STAGE_PLAYERS);

    assert_eq!(status, CANCELLED);
    assert_eq!(std::fs::read(&out).unwrap(), b"previous result");
}

#[test]
fn an_uncancelled_token_gives_the_same_bytes_as_no_token() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let plain = temp_out("plain");
    let with_token = temp_out("with-token");

    assert_eq!(parse_with_token(&demo, &plain, std::ptr::null()), 0, "{:?}", take_last_error());
    let token = cs2_cancel_token_new();
    let status = parse_with_token(&demo, &with_token, token);
    unsafe { cs2_cancel_token_free(token) };

    assert_eq!(status, 0, "{:?}", take_last_error());
    assert_eq!(std::fs::read(&plain).unwrap(), std::fs::read(&with_token).unwrap());
}

#[test]
fn a_new_token_works_after_a_cancelled_call() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let first = temp_out("again-1");
    let second = temp_out("again-2");
    assert_eq!(parse_cancelling_at(&demo, &first, STAGE_PLAYERS).0, CANCELLED);
    take_last_error();

    let token = cs2_cancel_token_new();
    let status = parse_with_token(&demo, &second, token);
    unsafe { cs2_cancel_token_free(token) };

    assert_eq!(status, 0, "{:?}", take_last_error());
    assert!(second.exists());
}

#[test]
fn cancelling_from_another_thread_through_the_c_function_stops_the_parse() {
    let Some(demo) = sample_demo_path() else {
        eprintln!("skipping: samples/test_demo.dem not present");
        return;
    };
    let out = temp_out("thread");
    let token = cs2_cancel_token_new();
    // Raw pointers are not Send; the address round-trips through usize like a C caller's handle.
    let token_addr = token as usize;
    let (tx, rx) = std::sync::mpsc::channel::<()>();
    let watcher = std::thread::spawn(move || {
        if rx.recv().is_ok() {
            unsafe { cs2_cancel_token_cancel(token_addr as *const Cs2CancelToken) };
        }
    });

    extern "C" fn notify(stage: u32, _percent: u32, user_data: *mut c_void) {
        if stage == STAGE_PLAYERS {
            let tx = unsafe { &*(user_data as *const std::sync::mpsc::Sender<()>) };
            let _ = tx.send(());
        }
    }
    let demo_c = CString::new(demo.to_str().unwrap()).unwrap();
    let out_c = CString::new(out.to_str().unwrap()).unwrap();
    let status = unsafe {
        cs2_parse_file(
            demo_c.as_ptr(),
            out_c.as_ptr(),
            Some(notify),
            &tx as *const std::sync::mpsc::Sender<()> as *mut c_void,
            token,
        )
    };
    drop(tx);
    watcher.join().unwrap();
    unsafe { cs2_cancel_token_free(token) };

    assert_eq!(status, CANCELLED, "last error: {:?}", take_last_error());
    assert!(!out.exists());
}
