//! One scan session as the app drives it: open, wait for paper (cancellable,
//! reconnecting when the connection breaks), scan one receipt, finish. Every
//! call blocks; the app runs them off its main thread and may call `cancel`
//! from any thread meanwhile.

use std::collections::VecDeque;
use std::io::Write;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use scanner_escl2::{
  Capabilities, FeederState, GrayImage, NetworkTransport, RecordingTransport, ScanSettings,
  Scanner, Transport, crop_to_paper, decode_page, scan_parameters,
};

use crate::address::connect;
use crate::diagnostics::SharedRecording;
use crate::problem::ScannerProblem;

/// How often the feeder is asked whether paper is in.
const POLL_INTERVAL: Duration = Duration::from_millis(500);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(5);
/// How long one reply may take; a long receipt's first image chunk comes
/// only after the scanner has pulled in part of the paper.
const REPLY_TIMEOUT: Duration = Duration::from_secs(30);
const RECEIPT_JPEG_QUALITY: u8 = 85;
/// How many times a broken connection is reopened while waiting for paper,
/// after 2, 4, 8 and 16 poll intervals (1, 2, 4, 8 s): long enough for the
/// scanner to let go of the broken session's lock. On the phone the DS-80W
/// session broke after about two minutes of waiting (#14 UAT, 2026-12-06).
const RECONNECT_ATTEMPTS: u32 = 4;

type SessionTransport = RecordingTransport<Box<dyn Transport + Send>, SharedRecording>;

struct OpenScanner {
  scanner: Scanner<SessionTransport>,
  capabilities: Capabilities,
}

enum Source {
  Address(String),
  /// One transport per connection, in order (fake scanners in tests).
  Transports(VecDeque<Box<dyn Transport + Send>>),
}

/// A receipt cut to the paper: a gray JPEG and its size in pixels.
#[derive(Debug, Clone, uniffi::Record)]
pub struct ScannedReceipt {
  pub jpeg: Vec<u8>,
  pub width: u32,
  pub height: u32,
  pub resolution: u32,
}

/// One session with the scanner.
#[derive(uniffi::Object)]
pub struct ScanSession {
  source: Mutex<Source>,
  open: Mutex<Option<OpenScanner>>,
  product: Mutex<Option<String>>,
  recording: SharedRecording,
  cancelled: AtomicBool,
  poll_interval: Duration,
  settings: ScanSettings,
}

impl ScanSession {
  fn with_source(source: Source, poll_interval: Duration) -> Arc<Self> {
    Arc::new(ScanSession {
      source: Mutex::new(source),
      open: Mutex::new(None),
      product: Mutex::new(None),
      recording: SharedRecording::default(),
      cancelled: AtomicBool::new(false),
      poll_interval,
      settings: ScanSettings::default(),
    })
  }

  /// Connects to the scanner at `address` and opens the session.
  pub fn connect(address: String) -> Result<Arc<Self>, ScannerProblem> {
    let session = ScanSession::new(address);
    session.open()?;
    Ok(session)
  }

  /// Opens a session over `transport` (a fake scanner in tests).
  pub fn over(
    transport: Box<dyn Transport + Send>,
    poll_interval: Duration,
  ) -> Result<Arc<Self>, ScannerProblem> {
    ScanSession::over_connections(vec![transport], poll_interval)
  }

  /// Opens a session over the first of `transports`; each reconnection
  /// takes the next one.
  pub fn over_connections(
    transports: Vec<Box<dyn Transport + Send>>,
    poll_interval: Duration,
  ) -> Result<Arc<Self>, ScannerProblem> {
    let session = ScanSession::with_source(Source::Transports(transports.into()), poll_interval);
    session.open()?;
    Ok(session)
  }

  fn transport(&self) -> Result<Box<dyn Transport + Send>, ScannerProblem> {
    let mut source = lock(&self.source);
    match &mut *source {
      Source::Transports(transports) => {
        transports
          .pop_front()
          .ok_or_else(|| ScannerProblem::NotReachable {
            detail: "no more connections".to_string(),
          })
      }
      Source::Address(address) => {
        let not_reachable = |error: &dyn std::fmt::Display| ScannerProblem::NotReachable {
          detail: format!("{address}: {error}"),
        };
        let stream = connect(address, CONNECT_TIMEOUT).map_err(|error| not_reachable(&error))?;
        stream
          .set_read_timeout(Some(REPLY_TIMEOUT))
          .and_then(|()| stream.set_write_timeout(Some(REPLY_TIMEOUT)))
          .map_err(|error| not_reachable(&error))?;
        let transport = NetworkTransport::open(stream).map_err(|error| not_reachable(&error))?;
        Ok(Box::new(transport))
      }
    }
  }

  /// Connects, locks the scanner and reads what it can do.
  fn connect_scanner(&self) -> Result<OpenScanner, ScannerProblem> {
    let transport = RecordingTransport::new(self.transport()?, self.recording.clone());
    let mut scanner = Scanner::open(transport)?;
    let capabilities = scanner.capabilities()?;
    *lock(&self.product) = capabilities.product.clone();
    scan_parameters(&capabilities, &self.settings)?;
    Ok(OpenScanner {
      scanner,
      capabilities,
    })
  }

  fn cancelled(&self) -> bool {
    self.cancelled.load(Ordering::SeqCst)
  }

  fn pause(&self) {
    std::thread::sleep(self.poll_interval);
  }

  /// Waits `polls` poll intervals, returning early when cancelled.
  fn pause_for(&self, polls: u32) {
    for _ in 0..polls {
      if self.cancelled() {
        return;
      }
      self.pause();
    }
  }

  fn note(&self, text: &str) {
    let mut recording = self.recording.clone();
    let _ = writeln!(recording, "# {text}");
  }
}

#[uniffi::export]
impl ScanSession {
  /// A session with the scanner at `address` (`host` or `host:port`); nothing
  /// is sent until `open`.
  #[uniffi::constructor]
  pub fn new(address: String) -> Arc<Self> {
    ScanSession::with_source(Source::Address(address), POLL_INTERVAL)
  }

  /// Connects, locks the scanner for this session and reads what it can do.
  pub fn open(&self) -> Result<(), ScannerProblem> {
    let scanner = self.connect_scanner()?;
    *lock(&self.open) = Some(scanner);
    Ok(())
  }

  /// The scanner's model as it reports it, e.g. `DS-80W`, once open.
  pub fn product(&self) -> Option<String> {
    lock(&self.product).clone()
  }

  /// Asks the feeder for paper until it is in, the scanner reports a
  /// problem, or `cancel` is called. A busy scanner (pulling in a sheet) is
  /// asked again. A broken connection is reopened up to four times, with
  /// growing pauses, before it is reported.
  pub fn wait_for_paper(&self) -> Result<(), ScannerProblem> {
    let mut open = lock(&self.open);
    if open.is_none() {
      return Err(ScannerProblem::NotOpen);
    }
    let mut reconnects = 0;
    loop {
      if self.cancelled() {
        return Err(ScannerProblem::Cancelled);
      }
      let state = match open.as_mut() {
        Some(current) => current.scanner.feeder_state().map_err(ScannerProblem::from),
        None => Err(ScannerProblem::ConnectionLost {
          detail: "reconnecting".to_string(),
        }),
      };
      match state {
        Ok(FeederState::Ready) => return Ok(()),
        Ok(FeederState::Empty | FeederState::Busy) => {
          reconnects = 0;
          self.pause();
        }
        Ok(FeederState::CoverOpen) => return Err(ScannerProblem::CoverOpen),
        Ok(FeederState::Other(detail)) => return Err(ScannerProblem::ScannerReport { detail }),
        Err(ScannerProblem::ConnectionLost { detail }) if reconnects < RECONNECT_ATTEMPTS => {
          reconnects += 1;
          // The connection is lost: no FIN, which could block on a dead read.
          if let Some(lost) = open.take() {
            lost.scanner.abandon();
          }
          self.note(&format!(
            "connection lost ({detail}); reconnecting, attempt {reconnects} of {RECONNECT_ATTEMPTS}"
          ));
          self.pause_for(1 << reconnects);
          if self.cancelled() {
            return Err(ScannerProblem::Cancelled);
          }
          match self.connect_scanner() {
            Ok(scanner) => *open = Some(scanner),
            Err(problem) => self.note(&format!("reconnecting: {problem}")),
          }
        }
        Err(problem) => {
          abandon_if_lost(&mut open, &problem);
          return Err(problem);
        }
      }
    }
  }

  /// Scans the paper in the feeder and returns it cut to the paper.
  pub fn scan(&self) -> Result<ScannedReceipt, ScannerProblem> {
    if self.cancelled.load(Ordering::SeqCst) {
      return Err(ScannerProblem::Cancelled);
    }
    let mut open = lock(&self.open);
    let current = open.as_mut().ok_or(ScannerProblem::NotOpen)?;
    let page = match current.scanner.scan(&current.capabilities, &self.settings) {
      Ok(page) => page,
      Err(error) => {
        let problem = ScannerProblem::from(error);
        abandon_if_lost(&mut open, &problem);
        return Err(problem);
      }
    };
    let receipt = crop_to_paper(&decode_page(&page)?);
    Ok(ScannedReceipt {
      jpeg: encode_jpeg(&receipt)?,
      width: receipt.width(),
      height: receipt.height(),
      resolution: page.resolution,
    })
  }

  /// Tells the scanner the session is over and releases it. Safe to call
  /// more than once and after a problem.
  pub fn finish(&self) {
    if let Some(open) = lock(&self.open).take() {
      let _ = open.scanner.close();
    }
  }

  /// Makes a waiting `wait_for_paper` return `Cancelled` within one poll.
  pub fn cancel(&self) {
    self.cancelled.store(true, Ordering::SeqCst);
  }

  /// Every exchange of this session so far, image bytes left out.
  pub fn recording(&self) -> String {
    self.recording.text_without_images()
  }
}

fn encode_jpeg(image: &GrayImage) -> Result<Vec<u8>, ScannerProblem> {
  let too_large = |_| ScannerProblem::Unreadable {
    detail: format!("{} × {} px is too large", image.width(), image.height()),
  };
  let width = u16::try_from(image.width()).map_err(too_large)?;
  let height = u16::try_from(image.height()).map_err(too_large)?;
  let mut jpeg = Vec::new();
  jpeg_encoder::Encoder::new(&mut jpeg, RECEIPT_JPEG_QUALITY)
    .encode(image.pixels(), width, height, jpeg_encoder::ColorType::Luma)
    .map_err(|error| ScannerProblem::Unreadable {
      detail: error.to_string(),
    })?;
  Ok(jpeg)
}

/// Gives up a session whose connection is lost, so `finish` sends no FIN
/// that could block on a dead read.
fn abandon_if_lost(open: &mut Option<OpenScanner>, problem: &ScannerProblem) {
  if matches!(problem, ScannerProblem::ConnectionLost { .. })
    && let Some(lost) = open.take()
  {
    lost.scanner.abandon();
  }
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
  mutex.lock().unwrap_or_else(PoisonError::into_inner)
}
