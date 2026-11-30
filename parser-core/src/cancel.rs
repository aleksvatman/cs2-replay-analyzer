//! Cooperative cancellation of a parse.
//!
//! A `CancelToken` is cloned to whoever may want to stop the parse (another thread, a UI
//! handler); `cancel()` flips a shared flag, which the vendored demoparser2 checks once per demo
//! frame (`third_party/demoparser`, `ParserInputs::cancel`) and `parse` checks between its
//! steps. A cancelled parse returns `ParseError::Cancelled` and drops everything it built.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

#[derive(Clone, Debug, Default)]
pub struct CancelToken {
    flag: Arc<AtomicBool>,
}

impl CancelToken {
    pub fn new() -> Self {
        Self::default()
    }

    /// Requests cancellation. Safe to call from any thread, any number of times; there is no
    /// way to undo it (create a new token for the next parse).
    pub fn cancel(&self) {
        self.flag.store(true, Ordering::Relaxed);
    }

    pub fn is_cancelled(&self) -> bool {
        self.flag.load(Ordering::Relaxed)
    }

    /// The shared flag handed to demoparser2.
    pub(crate) fn flag(&self) -> Arc<AtomicBool> {
        Arc::clone(&self.flag)
    }

    /// `Err(Cancelled)` once cancelled; used between parse steps.
    pub(crate) fn check(&self) -> Result<(), crate::ParseError> {
        if self.is_cancelled() {
            Err(crate::ParseError::Cancelled)
        } else {
            Ok(())
        }
    }
}
