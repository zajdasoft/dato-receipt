//! One scan session as the app drives it: open, wait for paper (cancellable),
//! scan one receipt, finish. Every call blocks; the app runs them off its
//! main thread and may call `cancel` from any thread meanwhile.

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

type SessionTransport = RecordingTransport<Box<dyn Transport + Send>, SharedRecording>;

struct OpenScanner {
  scanner: Scanner<SessionTransport>,
  capabilities: Capabilities,
}

enum Source {
  Address(String),
  Transport(Option<Box<dyn Transport + Send>>),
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
    let session = ScanSession::with_source(Source::Transport(Some(transport)), poll_interval);
    session.open()?;
    Ok(session)
  }

  fn transport(&self) -> Result<Box<dyn Transport + Send>, ScannerProblem> {
    let mut source = lock(&self.source);
    match &mut *source {
      Source::Transport(transport) => transport.take().ok_or(ScannerProblem::NotOpen),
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

  fn pause(&self) {
    std::thread::sleep(self.poll_interval);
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
    let transport = RecordingTransport::new(self.transport()?, self.recording.clone());
    let mut scanner = Scanner::open(transport)?;
    let capabilities = scanner.capabilities()?;
    *lock(&self.product) = capabilities.product.clone();
    scan_parameters(&capabilities, &self.settings)?;
    *lock(&self.open) = Some(OpenScanner {
      scanner,
      capabilities,
    });
    Ok(())
  }

  /// The scanner's model as it reports it, e.g. `DS-80W`, once open.
  pub fn product(&self) -> Option<String> {
    lock(&self.product).clone()
  }

  /// Asks the feeder for paper until it is in, the scanner reports a
  /// problem, or `cancel` is called.
  pub fn wait_for_paper(&self) -> Result<(), ScannerProblem> {
    let mut open = lock(&self.open);
    let open = open.as_mut().ok_or(ScannerProblem::NotOpen)?;
    loop {
      if self.cancelled.load(Ordering::SeqCst) {
        return Err(ScannerProblem::Cancelled);
      }
      match open.scanner.feeder_state()? {
        FeederState::Ready => return Ok(()),
        FeederState::Empty => self.pause(),
        FeederState::CoverOpen => return Err(ScannerProblem::CoverOpen),
        FeederState::Other(detail) => return Err(ScannerProblem::ScannerReport { detail }),
      }
    }
  }

  /// Scans the paper in the feeder and returns it cut to the paper.
  pub fn scan(&self) -> Result<ScannedReceipt, ScannerProblem> {
    if self.cancelled.load(Ordering::SeqCst) {
      return Err(ScannerProblem::Cancelled);
    }
    let mut open = lock(&self.open);
    let open = open.as_mut().ok_or(ScannerProblem::NotOpen)?;
    let page = open.scanner.scan(&open.capabilities, &self.settings)?;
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

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
  mutex.lock().unwrap_or_else(PoisonError::into_inner)
}
