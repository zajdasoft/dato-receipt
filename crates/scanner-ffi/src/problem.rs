//! Why the scanner did not scan, in the kinds the app explains to the user.

use scanner_escl2::{ImageError, ScanError, SessionError, TransportError};
use thiserror::Error;

/// Why a session did not produce a receipt. `detail` carries the technical
/// cause for the diagnostic recording, never for the user.
#[derive(Debug, Error, uniffi::Error)]
pub enum ScannerProblem {
  #[error("the scanner does not answer: {detail}")]
  NotReachable { detail: String },
  #[error("the connection to the scanner broke: {detail}")]
  ConnectionLost { detail: String },
  #[error("the scanner is in use by someone else")]
  Busy,
  /// The scanner kept answering BUSY after every retry.
  #[error("the scanner stayed busy")]
  StillBusy,
  #[error("the feeder has no paper")]
  NoPaper,
  #[error("the paper is jammed")]
  PaperJam,
  #[error("the scanner cover is open")]
  CoverOpen,
  #[error("the scan was cancelled on the scanner")]
  CancelledOnScanner,
  #[error("the scan was cancelled")]
  Cancelled,
  #[error("the scanner does not support {detail}")]
  Unsupported { detail: String },
  #[error("the scanner reported {detail}")]
  ScannerReport { detail: String },
  #[error("the scanner sent something unreadable: {detail}")]
  Unreadable { detail: String },
  #[error("the session is not open")]
  NotOpen,
}

impl From<SessionError> for ScannerProblem {
  fn from(error: SessionError) -> Self {
    match error {
      SessionError::Transport(error) => error.into(),
      SessionError::Message(error) => ScannerProblem::Unreadable {
        detail: error.to_string(),
      },
      SessionError::LockRefused => ScannerProblem::Busy,
      SessionError::Busy => ScannerProblem::StillBusy,
      SessionError::Unsupported(detail) => ScannerProblem::Unsupported { detail },
      SessionError::Protocol(detail) => ScannerProblem::Unreadable { detail },
      SessionError::Scan(error) => error.into(),
    }
  }
}

impl From<TransportError> for ScannerProblem {
  fn from(error: TransportError) -> Self {
    match error {
      TransportError::Io(error) => ScannerProblem::ConnectionLost {
        detail: error.to_string(),
      },
      TransportError::Refused => ScannerProblem::Busy,
      other => ScannerProblem::Unreadable {
        detail: other.to_string(),
      },
    }
  }
}

impl From<ScanError> for ScannerProblem {
  fn from(error: ScanError) -> Self {
    match error {
      ScanError::NoPaper => ScannerProblem::NoPaper,
      ScanError::PaperJam => ScannerProblem::PaperJam,
      ScanError::CoverOpen => ScannerProblem::CoverOpen,
      ScanError::Cancelled => ScannerProblem::CancelledOnScanner,
      ScanError::ParametersRejected => ScannerProblem::Unsupported {
        detail: "the scan parameters".to_string(),
      },
      ScanError::EndedWithoutPageEnd => ScannerProblem::Unreadable {
        detail: error.to_string(),
      },
      ScanError::Scanner(detail) => ScannerProblem::ScannerReport { detail },
    }
  }
}

impl From<ImageError> for ScannerProblem {
  fn from(error: ImageError) -> Self {
    ScannerProblem::Unreadable {
      detail: error.to_string(),
    }
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn scanner_reports_keep_their_kind() {
    assert!(matches!(
      ScannerProblem::from(SessionError::Scan(ScanError::PaperJam)),
      ScannerProblem::PaperJam
    ));
    assert!(matches!(
      ScannerProblem::from(SessionError::Scan(ScanError::Cancelled)),
      ScannerProblem::CancelledOnScanner
    ));
    assert!(matches!(
      ScannerProblem::from(SessionError::Busy),
      ScannerProblem::StillBusy
    ));
    assert!(matches!(
      ScannerProblem::from(SessionError::Transport(TransportError::Refused)),
      ScannerProblem::Busy
    ));
  }

  #[test]
  fn a_scanner_that_stays_busy_is_told_apart_from_one_in_use_elsewhere() {
    assert!(matches!(
      ScannerProblem::from(SessionError::Busy),
      ScannerProblem::StillBusy
    ));
    assert!(matches!(
      ScannerProblem::from(SessionError::LockRefused),
      ScannerProblem::Busy
    ));
    assert!(matches!(
      ScannerProblem::from(SessionError::Transport(TransportError::Refused)),
      ScannerProblem::Busy
    ));
  }

  #[test]
  fn a_broken_connection_is_told_apart_from_unreadable_bytes() {
    let broken = std::io::Error::new(std::io::ErrorKind::TimedOut, "timed out");

    assert!(matches!(
      ScannerProblem::from(SessionError::Transport(TransportError::Io(broken))),
      ScannerProblem::ConnectionLost { .. }
    ));
    assert!(matches!(
      ScannerProblem::from(SessionError::Transport(TransportError::Framing(
        "x".to_string()
      ))),
      ScannerProblem::Unreadable { .. }
    ));
  }
}
