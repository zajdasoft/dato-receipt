//! Regression tests from sessions with a real DS-80W over its Wi-Fi,
//! recorded by the iPhone app on 2026-12-06 (#14 UAT): the feeder state is
//! in the `STAT` data block; the scanner answers every passthrough frame, so
//! a request block announcing parameters gets an empty frame back before the
//! parameters are sent; and while it pulls in a sheet just inserted it
//! answers `STAT` with `#nrdBUSY`.

use std::cell::RefCell;
use std::io::{Cursor, Read, Write};
use std::rc::Rc;

use scanner_escl2::recording::parse_recording;
use std::time::Duration;

use scanner_escl2::{
  FeederState, NetworkTransport, ScanError, ScanSettings, Scanner, ScriptedTransport, SessionError,
};

/// Lock, `INFO`, `CAPA` and `STAT` with an empty feeder, as the DS-80W
/// answered (its serial number replaced by zeros).
const RECORDING: &str = include_str!("fixtures/ds80w-wifi-2026-12-06.rec");
/// `STAT` the moment the operator inserted a receipt (session 10:38:50Z):
/// the reply block `STATx0000000#nrdBUSY#---`, zero-padded to 64 bytes.
const STATUS_BUSY_HEX: &str = "535441547830303030303030236e726442555359232d2d2d";
/// `STAT` with paper in: no `ERR`, not busy.
const STATUS_READY: &str = "STATx0000000#nrdNONE#---";
/// The scanner's reply to the `PARA` parameters, from the same session.
const PARAMETERS_ACCEPTED: &str = "PARAx0000000#nrdNONE#parOK  #---";

struct MemoryStream {
  incoming: Cursor<Vec<u8>>,
  outgoing: Rc<RefCell<Vec<u8>>>,
}

impl Read for MemoryStream {
  fn read(&mut self, buffer: &mut [u8]) -> std::io::Result<usize> {
    self.incoming.read(buffer)
  }
}

impl Write for MemoryStream {
  fn write(&mut self, buffer: &[u8]) -> std::io::Result<usize> {
    self.outgoing.borrow_mut().extend_from_slice(buffer);
    Ok(buffer.len())
  }

  fn flush(&mut self) -> std::io::Result<()> {
    Ok(())
  }
}

fn frame(kind: [u8; 2], payload: &[u8]) -> Vec<u8> {
  let mut bytes = vec![b'I', b'S', kind[0], kind[1], 0x00, 0x0C];
  bytes.extend_from_slice(&u32::try_from(payload.len()).expect("small").to_be_bytes());
  bytes.extend_from_slice(&[0, 0]);
  bytes.extend_from_slice(payload);
  bytes
}

fn reply_block(text: &str) -> Vec<u8> {
  let mut block = text.as_bytes().to_vec();
  block.resize(64, 0);
  block
}

/// The frames the DS-80W sends for the recorded session: welcome, lock
/// acknowledgement, then one frame per recorded reply.
fn recorded_frames() -> Vec<u8> {
  let mut incoming = frame([0x80, 0x00], &[0, 0, 0, 0, 0]);
  incoming.extend(frame([0xA1, 0x00], &[0x06]));
  for exchange in parse_recording(RECORDING).expect("the fixture parses") {
    incoming.extend(frame([0xA0, 0x00], &exchange.reply));
  }
  incoming
}

#[test]
fn the_real_status_reply_reports_an_empty_feeder() {
  let transport = ScriptedTransport::from_recording(RECORDING).expect("the fixture parses");
  let mut scanner = Scanner::open(transport).expect("the scanner locks");

  let capabilities = scanner.capabilities().expect("capabilities are read");
  let state = scanner.feeder_state().expect("the status is read");

  assert_eq!(capabilities.product.as_deref(), Some("DS-80W"));
  assert_eq!(state, FeederState::Empty);
}

#[test]
fn a_command_with_parameters_reads_its_own_reply_over_the_network() {
  let mut incoming = recorded_frames();
  incoming.extend(frame([0xA0, 0x00], &[]));
  incoming.extend(frame([0xA0, 0x00], &reply_block(PARAMETERS_ACCEPTED)));
  incoming.extend(frame(
    [0xA0, 0x00],
    &reply_block("TRDTx0000000#nrdNONE#---"),
  ));
  incoming.extend(frame(
    [0xA0, 0x00],
    &reply_block("IMG x0000000#nrdNONE#errADF PE  #---"),
  ));
  let stream = MemoryStream {
    incoming: Cursor::new(incoming),
    outgoing: Rc::new(RefCell::new(Vec::new())),
  };
  let transport = NetworkTransport::open(stream).expect("the scanner accepts the lock");
  let mut scanner = Scanner::open(transport).expect("the scanner locks");
  let capabilities = scanner.capabilities().expect("capabilities are read");
  assert_eq!(scanner.feeder_state().ok(), Some(FeederState::Empty));

  let result = scanner.scan(&capabilities, &ScanSettings::default());

  assert!(
    matches!(result, Err(SessionError::Scan(ScanError::NoPaper))),
    "{:?}",
    result.err()
  );
}

fn padded_hex(hex: &str) -> String {
  format!("{hex:0<128}")
}

fn text_hex(text: &str) -> String {
  padded_hex(
    &text
      .bytes()
      .map(|byte| format!("{byte:02x}"))
      .collect::<String>(),
  )
}

#[test]
fn the_real_busy_status_while_paper_is_pulled_in_means_ask_again() {
  let status_request = "535441547830303030303030";
  let recording = format!(
    "{RECORDING}> {status_request} 64\n< {}\n> {status_request} 64\n< {}\n",
    padded_hex(STATUS_BUSY_HEX),
    text_hex(STATUS_READY)
  );
  let transport = ScriptedTransport::from_recording(&recording).expect("the recording parses");
  let mut scanner = Scanner::open(transport).expect("the scanner locks");
  scanner.capabilities().expect("capabilities are read");
  let mut pauses = 0;

  let waited = scanner.wait_for_paper(Duration::ZERO, &mut |_| pauses += 1);

  assert!(waited.is_ok(), "{waited:?}");
  assert_eq!(pauses, 2, "empty, then busy, then ready");
}

#[test]
fn the_real_busy_status_reads_as_busy_not_as_a_problem() {
  let status_request = "535441547830303030303030";
  let recording = format!(
    "{RECORDING}> {status_request} 64\n< {}\n",
    padded_hex(STATUS_BUSY_HEX)
  );
  let transport = ScriptedTransport::from_recording(&recording).expect("the recording parses");
  let mut scanner = Scanner::open(transport).expect("the scanner locks");
  scanner.capabilities().expect("capabilities are read");

  assert_eq!(scanner.feeder_state().ok(), Some(FeederState::Empty));
  assert_eq!(scanner.feeder_state().ok(), Some(FeederState::Busy));
}
