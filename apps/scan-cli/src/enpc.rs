//! Epson ENPC (EpsonNet Protocol) frames and the cableless Wi-Fi-setup
//! payloads, written from the DS-80W's observed behaviour
//! (`docs/ds80w-enpc-protocol.md`). Pure: no I/O, so it runs against fixtures.

use thiserror::Error;

/// `"EPSON"` plus type, devtype, devnum, function, result and length.
const HEADER_LENGTH: usize = 14;
const MAGIC: &[u8; 5] = b"EPSON";

/// Packet type bytes. A reply echoes the request's type, lower-cased.
pub const TYPE_QUERY: u8 = b'Q';
pub const TYPE_SET: u8 = b'S';
pub const TYPE_COMMAND: u8 = b'C';

/// Device classes used by the cableless flow.
pub const DEVICE_NETWORK_INTERFACE: u8 = 0x00;
pub const DEVICE_CABLELESS: u8 = 0x07;

/// Functions used by the cableless flow.
pub const FUNCTION_CABLELESS_CAPABILITY: u16 = 0x0000;
pub const FUNCTION_CABLELESS_WRITE: u16 = 0x0010;
pub const FUNCTION_LOCK: u16 = 0x0100;

/// Lock modes carried by the `0x0100` lock function.
pub const LOCK_MODE_UNLOCK: u8 = 0xf0;
pub const LOCK_MODE_COMMIT: u8 = 0x01;
/// Lock window in seconds, serialized as `UShort` (big-endian).
pub const LOCK_TIMEOUT_SECONDS: u16 = 0x003c;

/// Station mode and the 2.4 GHz channel the installer hardcodes.
const STATION_MODE: u8 = 0x01;
const CHANNEL: u8 = 0x0b;
/// The SSID field is a fixed 32-byte, zero-padded `ByteArray`.
pub const SSID_FIELD_LENGTH: usize = 32;

/// How the target network is secured, as the `SecurityMode` byte.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SecurityMode {
  Open,
  Wpa2Psk,
}

impl SecurityMode {
  fn byte(self) -> u8 {
    match self {
      SecurityMode::Open => 0x00,
      SecurityMode::Wpa2Psk => 0x04,
    }
  }
}

/// Result codes the scanner returns. `0x0000`, `0xe000` and `0x2000` are all
/// "accepted"; `0xffff` is a refusal.
pub const RESULT_STAGED: u16 = 0x0000;
pub const RESULT_NO_DATA: u16 = 0xe000;
pub const RESULT_ACCEPTED: u16 = 0x2000;
pub const RESULT_REFUSED: u16 = 0xffff;

/// A reply frame that did not parse as ENPC.
#[derive(Debug, Error, PartialEq, Eq)]
pub enum FrameError {
  #[error("the reply is {0} bytes, too short for an ENPC frame")]
  TooShort(usize),
  #[error("the reply does not start with the ENPC marker")]
  NotEnpc,
}

/// A parsed ENPC reply. The payload is whatever followed the 14-byte header.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Reply {
  pub type_byte: u8,
  pub device_type: u8,
  pub function: u16,
  pub result: u16,
  pub payload: Vec<u8>,
}

impl Reply {
  /// True when this reply answers a request of the given type, device class
  /// and function — the scanner echoes the request's type (lower-cased, though
  /// the case is not relied on), so a late reply to an earlier retry can be
  /// told apart from the one awaited.
  pub fn answers(&self, type_byte: u8, device_type: u8, function: u16) -> bool {
    self.type_byte.eq_ignore_ascii_case(&type_byte)
      && self.device_type == device_type
      && self.function == function
  }

  /// True when the result code means the scanner accepted the request: the
  /// DS-80W returns `0x0000`, `0xe000` or `0x2000` for "OK".
  pub fn is_accepted(&self) -> bool {
    matches!(
      self.result,
      RESULT_STAGED | RESULT_NO_DATA | RESULT_ACCEPTED
    )
  }

  /// True when the scanner refused the request (`0xffff`).
  pub fn is_refused(&self) -> bool {
    self.result == RESULT_REFUSED
  }
}

/// Builds an ENPC request frame. `result` is zero on a request.
pub fn encode(type_byte: u8, device_type: u8, function: u16, payload: &[u8]) -> Vec<u8> {
  let length = u16::try_from(payload.len()).unwrap_or(u16::MAX);
  let mut frame = Vec::with_capacity(HEADER_LENGTH + payload.len());
  frame.extend_from_slice(MAGIC);
  frame.push(type_byte);
  frame.push(device_type);
  frame.push(0x00);
  frame.extend_from_slice(&function.to_be_bytes());
  frame.extend_from_slice(&0u16.to_be_bytes());
  frame.extend_from_slice(&length.to_be_bytes());
  frame.extend_from_slice(payload);
  frame
}

/// Parses an ENPC reply frame.
pub fn parse(bytes: &[u8]) -> Result<Reply, FrameError> {
  if bytes.len() < HEADER_LENGTH {
    return Err(FrameError::TooShort(bytes.len()));
  }
  if &bytes[..5] != MAGIC {
    return Err(FrameError::NotEnpc);
  }
  Ok(Reply {
    type_byte: bytes[5],
    device_type: bytes[6],
    function: u16::from_be_bytes([bytes[8], bytes[9]]),
    result: u16::from_be_bytes([bytes[10], bytes[11]]),
    payload: bytes[HEADER_LENGTH..].to_vec(),
  })
}

/// `Q 07/0x0000`: the cableless reachability query. Its reply payload begins
/// with the scanner's 6-byte MAC, so it is also where the MAC is read.
pub fn reachability_query() -> Vec<u8> {
  encode(
    TYPE_QUERY,
    DEVICE_CABLELESS,
    FUNCTION_CABLELESS_CAPABILITY,
    &[],
  )
}

/// `S 00/0x0100` with `LockMode=0xf0`: opens the configuration transaction.
pub fn unlock(mac: &[u8; 6]) -> Vec<u8> {
  encode(
    TYPE_SET,
    DEVICE_NETWORK_INTERFACE,
    FUNCTION_LOCK,
    &lock_payload(mac, LOCK_MODE_UNLOCK),
  )
}

/// `S 00/0x0100` with `LockMode=0x01`: commits the staged write. The scanner
/// then applies the configuration and leaves Wi-Fi Direct on its own.
pub fn commit(mac: &[u8; 6]) -> Vec<u8> {
  encode(
    TYPE_SET,
    DEVICE_NETWORK_INTERFACE,
    FUNCTION_LOCK,
    &lock_payload(mac, LOCK_MODE_COMMIT),
  )
}

fn lock_payload(mac: &[u8; 6], lock_mode: u8) -> Vec<u8> {
  let mut payload = Vec::with_capacity(6 + 1 + 2);
  payload.extend_from_slice(mac);
  payload.push(lock_mode);
  payload.extend_from_slice(&LOCK_TIMEOUT_SECONDS.to_be_bytes());
  payload
}

/// `C 07/0x0010`: stages the station Wi-Fi. The SSID is written as its literal
/// UTF-8 bytes, zero-padded to 32 — never XML-escaped, the bug that stops
/// Epson's own installer joining a network whose name holds an apostrophe. The
/// passphrase, when present, is framed `[1-byte length][ASCII]`.
///
/// The caller guarantees the SSID is at most 32 bytes and the passphrase at
/// most 255 (`wifi_setup` validates both); a longer value is truncated rather
/// than silently corrupting following fields.
pub fn write_wireless(ssid: &[u8], security: SecurityMode, passphrase: Option<&[u8]>) -> Vec<u8> {
  let mut payload = Vec::with_capacity(2 + SSID_FIELD_LENGTH + 2 + 63);
  payload.push(STATION_MODE);
  payload.push(CHANNEL);
  let mut field = [0u8; SSID_FIELD_LENGTH];
  let taken = ssid.len().min(SSID_FIELD_LENGTH);
  field[..taken].copy_from_slice(&ssid[..taken]);
  payload.extend_from_slice(&field);
  payload.push(security.byte());
  if let Some(passphrase) = passphrase {
    let length = u8::try_from(passphrase.len()).unwrap_or(u8::MAX);
    payload.push(length);
    payload.extend_from_slice(&passphrase[..usize::from(length)]);
  }
  encode(
    TYPE_COMMAND,
    DEVICE_CABLELESS,
    FUNCTION_CABLELESS_WRITE,
    &payload,
  )
}

#[cfg(test)]
mod tests {
  use super::*;

  // A deliberately fake MAC — never the real scanner's.
  const FAKE_MAC: [u8; 6] = [0x02, 0x00, 0x00, 0xab, 0xcd, 0xef];

  #[test]
  fn a_request_frame_carries_the_marker_type_devtype_function_and_length() {
    let frame = encode(
      TYPE_QUERY,
      DEVICE_CABLELESS,
      FUNCTION_CABLELESS_CAPABILITY,
      &[],
    );

    assert_eq!(
      frame,
      [
        b'E', b'P', b'S', b'O', b'N', b'Q', 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
      ]
    );
  }

  #[test]
  fn a_reply_parses_to_its_type_function_result_and_payload() {
    let reply = parse(&[
      b'E', b'P', b'S', b'O', b'N', b'q', 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0xaa,
      0xbb,
    ])
    .expect("parses");

    assert_eq!(reply.type_byte, b'q');
    assert_eq!(reply.device_type, 0x07);
    assert_eq!(reply.function, 0x0000);
    assert_eq!(reply.result, 0x0000);
    assert_eq!(reply.payload, vec![0xaa, 0xbb]);
  }

  #[test]
  fn a_reply_answers_only_its_own_type_devtype_and_function() {
    let reply = parse(&encode_reply(b'q', 0x07, 0x0000, 0x0000, &[])).expect("parses");

    assert!(reply.answers(TYPE_QUERY, DEVICE_CABLELESS, FUNCTION_CABLELESS_CAPABILITY));
    assert!(!reply.answers(TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK));
  }

  #[test]
  fn a_short_or_foreign_frame_does_not_parse() {
    assert_eq!(parse(&[1, 2, 3]), Err(FrameError::TooShort(3)));
    assert_eq!(parse(b"HTTP/1.1 200 xxxx"), Err(FrameError::NotEnpc));
  }

  #[test]
  fn unlock_and_commit_carry_the_mac_lock_mode_and_timeout() {
    assert_eq!(
      unlock(&FAKE_MAC),
      encode(
        TYPE_SET,
        DEVICE_NETWORK_INTERFACE,
        FUNCTION_LOCK,
        &[0x02, 0x00, 0x00, 0xab, 0xcd, 0xef, 0xf0, 0x00, 0x3c]
      )
    );
    assert_eq!(
      commit(&FAKE_MAC),
      encode(
        TYPE_SET,
        DEVICE_NETWORK_INTERFACE,
        FUNCTION_LOCK,
        &[0x02, 0x00, 0x00, 0xab, 0xcd, 0xef, 0x01, 0x00, 0x3c]
      )
    );
  }

  #[test]
  fn an_open_write_is_station_channel_padded_ssid_and_a_zero_security_byte() {
    let frame = write_wireless(b"DATOTEST", SecurityMode::Open, None);
    let payload = parse_request_payload(&frame);

    assert_eq!(payload[0], 0x01, "station mode");
    assert_eq!(payload[1], 0x0b, "channel 11");
    assert_eq!(&payload[2..10], b"DATOTEST");
    assert!(
      payload[10..34].iter().all(|byte| *byte == 0),
      "zero padding"
    );
    assert_eq!(payload.len(), 2 + 32 + 1, "no password field when open");
    assert_eq!(payload[34], 0x00, "security mode open");
  }

  #[test]
  fn a_wpa2_write_appends_the_length_prefixed_passphrase() {
    let frame = write_wireless(b"home", SecurityMode::Wpa2Psk, Some(b"swordfish"));
    let payload = parse_request_payload(&frame);

    assert_eq!(payload[34], 0x04, "security mode WPA2-PSK");
    assert_eq!(payload[35], 9, "one-byte length prefix");
    assert_eq!(&payload[36..], b"swordfish");
  }

  #[test]
  fn the_ssid_apostrophe_goes_out_as_a_literal_byte_not_xml_escaped() {
    let frame = write_wireless("Jiri's phone".as_bytes(), SecurityMode::Open, None);
    let payload = parse_request_payload(&frame);

    assert_eq!(&payload[2..14], b"Jiri's phone");
    assert_eq!(payload[6], 0x27, "the apostrophe is one 0x27 byte");
    let text = String::from_utf8_lossy(&payload[2..34]);
    assert!(!text.contains("&apos;"), "never XML-escaped: {text}");
  }

  fn encode_reply(
    type_byte: u8,
    device_type: u8,
    function: u16,
    result: u16,
    payload: &[u8],
  ) -> Vec<u8> {
    let mut frame = encode(type_byte, device_type, function, payload);
    frame[10..12].copy_from_slice(&result.to_be_bytes());
    frame
  }

  fn parse_request_payload(frame: &[u8]) -> Vec<u8> {
    frame[HEADER_LENGTH..].to_vec()
  }
}
