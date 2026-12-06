//! The scanner protocol for the mobile apps, through UniFFI.

use std::sync::Arc;
use std::time::Duration;

use scanner_escl2::Transport;
use thiserror::Error;

uniffi::setup_scaffolding!();

/// Why the scanner did not scan.
#[derive(Debug, Error, uniffi::Error)]
pub enum ScannerProblem {
  #[error("the scanner does not answer at {detail}")]
  NotReachable { detail: String },
  #[error("the scan was cancelled")]
  Cancelled,
  #[error("the paper is jammed")]
  PaperJam,
}

/// A scanned receipt cut to the paper.
#[derive(Debug, Clone, uniffi::Record)]
pub struct ScannedReceipt {
  pub jpeg: Vec<u8>,
  pub width: u32,
  pub height: u32,
  pub resolution: u32,
}

/// One session with the scanner.
#[derive(uniffi::Object)]
pub struct ScanSession;

impl ScanSession {
  pub fn over(
    _transport: Box<dyn Transport + Send>,
    _poll_interval: Duration,
  ) -> Result<Arc<Self>, ScannerProblem> {
    Err(ScannerProblem::Cancelled)
  }
}

#[uniffi::export]
impl ScanSession {
  #[uniffi::constructor]
  pub fn connect(address: String) -> Result<Arc<Self>, ScannerProblem> {
    Err(ScannerProblem::NotReachable { detail: address })
  }

  pub fn product(&self) -> Option<String> {
    None
  }

  pub fn wait_for_paper(&self) -> Result<(), ScannerProblem> {
    Err(ScannerProblem::Cancelled)
  }

  pub fn scan(&self) -> Result<ScannedReceipt, ScannerProblem> {
    Err(ScannerProblem::Cancelled)
  }

  pub fn finish(&self) {}

  pub fn cancel(&self) {}

  pub fn recording(&self) -> String {
    String::new()
  }
}

#[uniffi::export]
pub fn scanner_is_reachable(_address: String, _timeout_milliseconds: u32) -> bool {
  false
}

pub fn scanner_address(address: &str) -> String {
  address.to_string()
}
