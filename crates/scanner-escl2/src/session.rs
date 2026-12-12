//! A scanner session: lock, read capabilities, wait for paper, scan one page
//! up to the feeder's maximum length, finish.

use std::time::Duration;

use thiserror::Error;

use crate::capabilities::{Capabilities, TransferFormat};
use crate::message::{
  Command, MessageError, REPLY_BLOCK_LENGTH, Reply, decode_numbers, decode_reply, encode_integer,
  encode_number, encode_request, parse_tokens,
};
use crate::transport::{Transport, TransportError};

const LOCK_REQUEST: [u8; 2] = [0x1C, b'X'];
const ACKNOWLEDGE: u8 = 0x06;
const GRAY_8_BIT: &str = "M008";
// How long `wait_for_paper` keeps retrying a scanner that answers the status
// poll with BUSY before it gives up. BUSY means "not ready, retry" like an
// empty feeder, but a scanner wedged busy must not wait forever.
const BUSY_TIMEOUT: Duration = Duration::from_secs(15);

/// Why a scan did not produce a page.
#[derive(Debug, Error, PartialEq, Eq)]
pub enum ScanError {
  #[error("the feeder has no paper")]
  NoPaper,
  #[error("the paper is jammed")]
  PaperJam,
  #[error("the scanner cover is open")]
  CoverOpen,
  #[error("the scan was cancelled on the scanner")]
  Cancelled,
  #[error("the scanner refused the scan parameters")]
  ParametersRejected,
  #[error("the scanner ended the transfer without reporting the page size")]
  EndedWithoutPageEnd,
  #[error("the scanner reported {0:?}")]
  Scanner(String),
}

/// Problems in a scanner session.
#[derive(Debug, Error)]
pub enum SessionError {
  #[error(transparent)]
  Transport(#[from] TransportError),
  #[error(transparent)]
  Message(#[from] MessageError),
  #[error("the scanner did not accept the session lock")]
  LockRefused,
  #[error("the scanner is busy")]
  Busy,
  #[error("the scanner does not support {0}")]
  Unsupported(String),
  #[error("the scanner sent {0}")]
  Protocol(String),
  #[error(transparent)]
  Scan(#[from] ScanError),
}

/// The gamma curve the scanner applies.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Gamma {
  /// User gamma 1.0 (`UG10`).
  UserGamma10,
  /// User gamma 1.8 (`UG18`).
  UserGamma18,
}

impl Gamma {
  fn code(self) -> &'static str {
    match self {
      Gamma::UserGamma10 => "UG10",
      Gamma::UserGamma18 => "UG18",
    }
  }
}

/// What we ask of a scan. Area and limits are not here: they come from the
/// scanner's capabilities.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ScanSettings {
  /// Dots per inch, one of the resolutions the scanner lists.
  pub resolution: u32,
  /// JPEG quality, within the range the scanner reports.
  pub jpeg_quality: u32,
  pub gamma: Option<Gamma>,
  /// Bytes the scanner sends per image chunk.
  pub transfer_buffer_size: u32,
}

impl Default for ScanSettings {
  fn default() -> Self {
    ScanSettings {
      resolution: 300,
      jpeg_quality: 90,
      gamma: Some(Gamma::UserGamma18),
      transfer_buffer_size: 262_144,
    }
  }
}

/// The feeder as the scanner reports it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum FeederState {
  Ready,
  Empty,
  /// The scanner answers `#nrdBUSY`, as the DS-80W does while it pulls in
  /// a sheet just inserted: ask again.
  Busy,
  CoverOpen,
  Other(String),
}

/// One scanned page: the JPEG stream as sent (its header declares the
/// requested height) and the real page size reported at page end, in pixels.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ScannedPage {
  pub jpeg: Vec<u8>,
  pub width: u32,
  pub height: u32,
  pub resolution: u32,
}

/// How often a command the scanner answers `#nrdBUSY` is sent again, and
/// how long apart. The scanner is busy only for a moment (SANE's epsonds
/// backend retries too). `STAT` is not retried here: it reports
/// `FeederState::Busy`, which `wait_for_paper` waits through for at most
/// `BUSY_TIMEOUT`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BusyRetry {
  pub attempts: u32,
  pub interval: Duration,
}

impl Default for BusyRetry {
  fn default() -> Self {
    BusyRetry {
      attempts: 10,
      interval: Duration::from_millis(500),
    }
  }
}

/// A locked session with one scanner. The lock is released by `Finish`,
/// which `close` sends; if the session is dropped without a clean `close`
/// (an error on the scan path), `Drop` still sends `Finish` once, best-effort,
/// so the scanner is not left locked until a power cycle.
pub struct Scanner<T: Transport> {
  transport: Option<T>,
  busy_retry: BusyRetry,
}

impl<T: Transport> Scanner<T> {
  /// Locks the scanner for this session.
  pub fn open(mut transport: T) -> Result<Self, SessionError> {
    let answer = transport.exchange(&LOCK_REQUEST, 1)?;
    if answer.first() != Some(&ACKNOWLEDGE) {
      return Err(SessionError::LockRefused);
    }
    Ok(Scanner {
      transport: Some(transport),
      busy_retry: BusyRetry::default(),
    })
  }

  /// Retries busy commands with `busy_retry` instead of the default.
  pub fn with_busy_retry(mut self, busy_retry: BusyRetry) -> Self {
    self.busy_retry = busy_retry;
    self
  }

  /// Reads what the scanner can do.
  pub fn capabilities(&mut self) -> Result<Capabilities, SessionError> {
    let information = self.request_tokens(Command::Information)?;
    let capabilities = self.request_tokens(Command::Capabilities)?;
    Ok(Capabilities::from_tokens(&information, &capabilities))
  }

  /// Asks the scanner whether paper is in the feeder.
  pub fn feeder_state(&mut self) -> Result<FeederState, SessionError> {
    // The command reads the data block's tokens too: the DS-80W and the
    // ES-50 report the feeder state there, not in the reply block.
    match self.command(Command::Status, None) {
      Ok((reply, _)) => Ok(feeder_state(&reply)),
      Err(SessionError::Busy) => Ok(FeederState::Busy),
      Err(error) => Err(error),
    }
  }

  /// Polls the feeder every `interval` until paper is in, calling `pause`
  /// between polls.
  pub fn wait_for_paper(
    &mut self,
    interval: Duration,
    pause: &mut dyn FnMut(Duration),
  ) -> Result<(), SessionError> {
    let mut busy_for = Duration::ZERO;
    loop {
      match self.feeder_state()? {
        FeederState::Ready => return Ok(()),
        FeederState::Empty => {
          busy_for = Duration::ZERO;
          pause(interval);
        }
        FeederState::Busy => {
          if busy_for >= BUSY_TIMEOUT {
            return Err(SessionError::Busy);
          }
          pause(interval);
          busy_for = busy_for.saturating_add(interval);
        }
        FeederState::CoverOpen => return Err(ScanError::CoverOpen.into()),
        FeederState::Other(report) => return Err(ScanError::Scanner(report).into()),
      }
    }
  }

  /// Scans one page from the feeder in 8-bit gray JPEG, requesting the
  /// feeder's largest area, and returns it with the size from page end.
  pub fn scan(
    &mut self,
    capabilities: &Capabilities,
    settings: &ScanSettings,
  ) -> Result<ScannedPage, SessionError> {
    let parameters = scan_parameters(capabilities, settings)?;
    let (reply, _) = self.command(Command::Parameters, Some(parameters.as_bytes()))?;
    if reply
      .token("par")
      .is_some_and(|token| token.value.starts_with(b"FAIL"))
    {
      return Err(ScanError::ParametersRejected.into());
    }
    check_scan_reply(&reply)?;
    let (reply, _) = self.command(Command::TransferData, None)?;
    check_scan_reply(&reply)?;
    let mut jpeg = Vec::new();
    loop {
      let (reply, data) = self.command(Command::Image, None)?;
      check_scan_reply(&reply)?;
      let back_side = reply
        .token("typ")
        .is_some_and(|token| token.value == b"IMGB");
      if back_side {
        continue;
      }
      jpeg.extend_from_slice(&data);
      if let Some(page_end) = reply.token("pen") {
        let size = decode_numbers(&page_end.value).unwrap_or_default();
        let [width, height] = size.as_slice() else {
          return Err(SessionError::Protocol(format!(
            "page end {:?}",
            page_end.text()
          )));
        };
        return Ok(ScannedPage {
          jpeg,
          width: *width,
          height: *height,
          resolution: settings.resolution,
        });
      }
      if reply.token("lft").is_some() {
        return Err(ScanError::EndedWithoutPageEnd.into());
      }
    }
  }

  /// Tells the scanner the session is finished and hands back the transport.
  /// `Finish` is sent once: when it fails, the transport is dropped without
  /// a second `Finish`.
  pub fn close(mut self) -> Result<T, SessionError> {
    let finished = self.command(Command::Finish, None);
    let transport = self.transport.take().ok_or_else(disconnected)?;
    finished.map(|_| transport)
  }

  /// Gives the session up without `Finish`, for a connection already lost:
  /// nothing more is sent over it.
  pub fn abandon(mut self) {
    self.transport = None;
  }

  fn request_tokens(
    &mut self,
    command: Command,
  ) -> Result<Vec<crate::message::Token>, SessionError> {
    let (reply, _) = self.command(command, None)?;
    Ok(reply.tokens)
  }

  /// Sends `command` and reads its reply block and data. Except for image
  /// data, the data block carries tokens too (the DS-80W reports the feeder
  /// state in the `STAT` data block); they are added to the reply's tokens.
  fn command(
    &mut self,
    command: Command,
    parameters: Option<&[u8]>,
  ) -> Result<(Reply, Vec<u8>), SessionError> {
    let mut retries_left = self.busy_retry.attempts;
    loop {
      let (reply, data) = self.command_once(command, parameters)?;
      let busy = reply
        .token("nrd")
        .is_some_and(|token| token.value.starts_with(b"BUSY"));
      if !busy {
        return Ok((reply, data));
      }
      if command == Command::Status || retries_left == 0 {
        return Err(SessionError::Busy);
      }
      retries_left -= 1;
      std::thread::sleep(self.busy_retry.interval);
    }
  }

  fn command_once(
    &mut self,
    command: Command,
    parameters: Option<&[u8]>,
  ) -> Result<(Reply, Vec<u8>), SessionError> {
    let transport = self.transport.as_mut().ok_or_else(disconnected)?;
    let block = match parameters {
      Some(parameters) => {
        transport.exchange(&encode_request(command, parameters.len()), 0)?;
        transport.exchange(parameters, REPLY_BLOCK_LENGTH)?
      }
      None => transport.exchange(&encode_request(command, 0), REPLY_BLOCK_LENGTH)?,
    };
    let mut reply = decode_reply(command, &block)?;
    if reply.data_length == 0 {
      return Ok((reply, Vec::new()));
    }
    let data = transport.exchange(&[], reply.data_length)?;
    if data.len() != reply.data_length {
      return Err(SessionError::Protocol(format!(
        "{} data bytes instead of the announced {}",
        data.len(),
        reply.data_length
      )));
    }
    if command != Command::Image {
      reply.tokens.extend(parse_tokens(&data));
    }
    Ok((reply, data))
  }
}

impl<T: Transport> Drop for Scanner<T> {
  fn drop(&mut self) {
    // A clean close took the transport; otherwise release the lock with one
    // best-effort FIN, without busy retries, so a drop never waits long.
    if self.transport.is_some() {
      let _ = self.command_once(Command::Finish, None);
    }
  }
}

fn disconnected() -> SessionError {
  TransportError::Io(std::io::ErrorKind::NotConnected.into()).into()
}

/// Builds the `PARA` block: feeder, 8-bit gray, JPEG at the chosen quality,
/// resolution, chunk size and the acquisition area at the feeder's largest
/// size. Refuses anything the capabilities do not offer.
pub fn scan_parameters(
  capabilities: &Capabilities,
  settings: &ScanSettings,
) -> Result<String, SessionError> {
  let feeder = capabilities
    .feeder
    .as_ref()
    .ok_or_else(|| SessionError::Unsupported("a document feeder".to_string()))?;
  let area = feeder
    .largest_area()
    .ok_or_else(|| SessionError::Unsupported("a reported feeder area".to_string()))?;
  if !capabilities.formats.contains(&TransferFormat::Jpeg) {
    return Err(SessionError::Unsupported("JPEG transfer".to_string()));
  }
  if capabilities
    .jpeg_quality
    .is_some_and(|range| !range.contains(settings.jpeg_quality))
  {
    return Err(SessionError::Unsupported(format!(
      "JPEG quality {}",
      settings.jpeg_quality
    )));
  }
  if capabilities
    .resolutions
    .as_ref()
    .is_some_and(|resolutions| !resolutions.accepts(settings.resolution))
  {
    return Err(SessionError::Unsupported(format!(
      "{} dpi",
      settings.resolution
    )));
  }
  if !capabilities.color_modes.is_empty()
    && !capabilities
      .color_modes
      .iter()
      .any(|mode| mode == GRAY_8_BIT)
  {
    return Err(SessionError::Unsupported("8-bit gray".to_string()));
  }
  let pixels = area.in_pixels(settings.resolution);
  let resolution = encode_number(settings.resolution)?;
  let mut parameters = format!(
    "#ADF#COL{GRAY_8_BIT}#FMTJPG #JPG{}",
    encode_number(settings.jpeg_quality)?
  );
  if let Some(gamma) = settings.gamma {
    parameters.push_str(&format!("#GMM{}", gamma.code()));
  }
  parameters.push_str(&format!(
    "#RSM{resolution}#RSS{resolution}#BSZ{}#ACQ{}{}{}{}",
    encode_integer(settings.transfer_buffer_size)?,
    encode_integer(0)?,
    encode_integer(0)?,
    encode_integer(pixels.width)?,
    encode_integer(pixels.height)?,
  ));
  Ok(parameters)
}

fn feeder_state(reply: &Reply) -> FeederState {
  let Some(error) = reply.token("ERR") else {
    return FeederState::Ready;
  };
  let report = error.text();
  match (report.get(..4), report.get(4..).map(str::trim_end)) {
    (Some("ADF "), Some("PE")) => FeederState::Empty,
    (Some("ADF "), Some("OPN")) => FeederState::CoverOpen,
    _ => FeederState::Other(report),
  }
}

fn check_scan_reply(reply: &Reply) -> Result<(), ScanError> {
  if reply
    .token("atn")
    .is_some_and(|token| token.value.starts_with(b"CAN"))
  {
    return Err(ScanError::Cancelled);
  }
  let Some(error) = reply.token("err") else {
    return Ok(());
  };
  let report = error.text();
  Err(match report.get(4..).map(str::trim_end) {
    Some("PE") => ScanError::NoPaper,
    Some("PJ") => ScanError::PaperJam,
    Some("OPN") => ScanError::CoverOpen,
    _ => ScanError::Scanner(report),
  })
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::fake::{DS80W_CAPABILITIES, DS80W_INFORMATION, FakePage, FakeScanner};
  use crate::recording::{RecordingTransport, parse_recording};

  fn finish_requests(recording: &str) -> usize {
    let finish = encode_request(Command::Finish, 0);
    parse_recording(recording)
      .expect("recording parses")
      .iter()
      .filter(|exchange| exchange.request == finish)
      .count()
  }

  #[test]
  fn a_dropped_scanner_sends_a_finish() {
    let mut recording = Vec::new();
    let scanner = Scanner::open(RecordingTransport::new(
      FakeScanner::ds80w(),
      &mut recording,
    ))
    .expect("opens");
    drop(scanner);

    let text = String::from_utf8(recording).expect("recording is text");
    assert_eq!(
      finish_requests(&text),
      1,
      "a bare drop still releases the lock"
    );
  }

  #[test]
  fn a_closed_scanner_sends_exactly_one_finish() {
    let mut recording = Vec::new();
    let scanner = Scanner::open(RecordingTransport::new(
      FakeScanner::ds80w(),
      &mut recording,
    ))
    .expect("opens");
    let transport = scanner.close().expect("session closes");
    drop(transport);

    let text = String::from_utf8(recording).expect("recording is text");
    assert_eq!(
      finish_requests(&text),
      1,
      "a clean close sends one FIN and the later drop adds none"
    );
  }

  #[test]
  fn a_dropped_scanner_tries_its_finish_once_even_when_busy() {
    let mut recording = Vec::new();
    let scanner = Scanner::open(RecordingTransport::new(
      FakeScanner::ds80w().with_busy("FIN ", usize::MAX),
      &mut recording,
    ))
    .expect("opens")
    .with_busy_retry(BusyRetry {
      attempts: 3,
      interval: Duration::ZERO,
    });
    drop(scanner);

    let text = String::from_utf8(recording).expect("recording is text");
    assert_eq!(
      finish_requests(&text),
      1,
      "the drop's FIN is best effort: one attempt, no busy retries"
    );
  }

  /// The fake DS-80W behind a connection that fails every `FIN`, counting them.
  struct FailingFinish {
    scanner: FakeScanner,
    finishes: std::rc::Rc<std::cell::Cell<usize>>,
  }

  impl Transport for FailingFinish {
    fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
      if request == encode_request(Command::Finish, 0) {
        self.finishes.set(self.finishes.get() + 1);
        return Err(TransportError::Io(std::io::ErrorKind::TimedOut.into()));
      }
      self.scanner.exchange(request, reply_length)
    }
  }

  #[test]
  fn a_failed_close_sends_exactly_one_finish() {
    let finishes = std::rc::Rc::new(std::cell::Cell::new(0));
    let scanner = Scanner::open(FailingFinish {
      scanner: FakeScanner::ds80w(),
      finishes: std::rc::Rc::clone(&finishes),
    })
    .expect("opens");

    let result = scanner.close();

    assert!(matches!(result, Err(SessionError::Transport(_))));
    assert_eq!(
      finishes.get(),
      1,
      "the failed close's FIN is not sent again on drop"
    );
  }

  #[test]
  fn an_abandoned_scanner_sends_no_finish() {
    let finishes = std::rc::Rc::new(std::cell::Cell::new(0));
    let scanner = Scanner::open(FailingFinish {
      scanner: FakeScanner::ds80w(),
      finishes: std::rc::Rc::clone(&finishes),
    })
    .expect("opens");

    scanner.abandon();

    assert_eq!(finishes.get(), 0, "a lost connection gets no FIN");
  }

  #[test]
  fn wait_for_paper_retries_through_a_transient_busy() {
    let fake = FakeScanner::ds80w()
      .with_busy("STAT", 3)
      .with_page(FakePage {
        jpeg: vec![0xFF, 0xD8],
        width: 1,
        height: 1,
      });
    let mut scanner = Scanner::open(fake).expect("scanner opens");
    let mut pauses = 0u32;

    scanner
      .wait_for_paper(Duration::from_secs(1), &mut |_| pauses += 1)
      .expect("paper is ready once the busy clears");

    assert_eq!(pauses, 3, "one pause per transient busy, then ready");
  }

  #[test]
  fn wait_for_paper_gives_up_after_a_persistent_busy() {
    // More BUSY replies than the bound will ever poll.
    let fake = FakeScanner::ds80w().with_busy("STAT", usize::MAX);
    let mut scanner = Scanner::open(fake).expect("scanner opens");
    let mut waited = Duration::ZERO;

    let result = scanner.wait_for_paper(Duration::from_secs(1), &mut |interval| waited += interval);

    assert!(matches!(result, Err(SessionError::Busy)), "{result:?}");
    assert_eq!(
      waited, BUSY_TIMEOUT,
      "it waited out the bound, then gave up"
    );
  }

  fn ds80w() -> Capabilities {
    Capabilities::from_tokens(
      &parse_tokens(DS80W_INFORMATION.as_bytes()),
      &parse_tokens(DS80W_CAPABILITIES.as_bytes()),
    )
  }

  fn reply(code: Command, tokens: &str) -> Reply {
    let mut block = format!("{}x0000000{tokens}", code.code()).into_bytes();
    block.resize(64, 0);
    decode_reply(code, &block).unwrap_or(Reply {
      code: String::new(),
      data_length: 0,
      tokens: Vec::new(),
    })
  }

  #[test]
  fn parameters_request_the_maximum_area_in_gray_jpeg() {
    let parameters = scan_parameters(&ds80w(), &ScanSettings::default()).unwrap_or_default();

    assert_eq!(
      parameters,
      "#ADF#COLM008#FMTJPG #JPGd090#GMMUG18#RSMd300#RSSd300#BSZi0262144#ACQi0000000i0000000i0002550i0021600"
    );
  }

  #[test]
  fn parameters_without_gamma_leave_it_to_the_scanner() {
    let settings = ScanSettings {
      gamma: None,
      ..ScanSettings::default()
    };

    let parameters = scan_parameters(&ds80w(), &settings).unwrap_or_default();

    assert!(!parameters.contains("#GMM"), "{parameters}");
  }

  #[test]
  fn an_unlisted_resolution_is_refused() {
    let settings = ScanSettings {
      resolution: 150,
      ..ScanSettings::default()
    };

    assert!(matches!(
      scan_parameters(&ds80w(), &settings),
      Err(SessionError::Unsupported(_))
    ));
  }

  #[test]
  fn a_scanner_without_jpeg_or_feeder_is_refused() {
    let mut no_jpeg = ds80w();
    no_jpeg.formats = vec![TransferFormat::Raw];
    let mut no_feeder = ds80w();
    no_feeder.feeder = None;

    assert!(matches!(
      scan_parameters(&no_jpeg, &ScanSettings::default()),
      Err(SessionError::Unsupported(_))
    ));
    assert!(matches!(
      scan_parameters(&no_feeder, &ScanSettings::default()),
      Err(SessionError::Unsupported(_))
    ));
  }

  #[test]
  fn the_feeder_state_reads_the_status_error() {
    assert_eq!(
      feeder_state(&reply(Command::Status, "")),
      FeederState::Ready
    );
    assert_eq!(
      feeder_state(&reply(Command::Status, "#ERRADF PE ")),
      FeederState::Empty
    );
    assert_eq!(
      feeder_state(&reply(Command::Status, "#ERRADF OPN")),
      FeederState::CoverOpen
    );
    assert_eq!(
      feeder_state(&reply(Command::Status, "#ERRADF ERR")),
      FeederState::Other("ADF ERR".to_string())
    );
  }

  #[test]
  fn scan_errors_map_to_their_cause() {
    assert_eq!(check_scan_reply(&reply(Command::Image, "#typIMGA")), Ok(()));
    assert_eq!(
      check_scan_reply(&reply(Command::Image, "#errADF PJ ")),
      Err(ScanError::PaperJam)
    );
    assert_eq!(
      check_scan_reply(&reply(Command::Image, "#errADF PE ")),
      Err(ScanError::NoPaper)
    );
    assert_eq!(
      check_scan_reply(&reply(Command::Image, "#atnCAN ")),
      Err(ScanError::Cancelled)
    );
    assert_eq!(
      check_scan_reply(&reply(Command::Image, "#errADF DFED")),
      Err(ScanError::Scanner("ADF DFED".to_string()))
    );
  }
}
