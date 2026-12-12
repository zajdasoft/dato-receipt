//! The scanner protocol (`scanner-escl2`) for the mobile apps, through
//! UniFFI: one scan session, reachability, and a diagnostic recording.

mod address;
mod diagnostics;
mod problem;
mod session;

pub use address::{scanner_address, scanner_is_reachable};
pub use diagnostics::leave_out_images;
pub use problem::ScannerProblem;
pub use session::{Connect, Connection, Greeting, Interrupt, ScanSession, ScannedReceipt};

uniffi::setup_scaffolding!();
