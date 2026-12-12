//! The scanner's network transport: TCP, each message in a 12-byte frame
//! that starts with `IS`, as the DS-80W behaves on its Wi-Fi Direct network.

use std::io::{Read, Write};
use std::net::{IpAddr, SocketAddr, TcpStream, ToSocketAddrs};
use std::time::Duration;

use crate::transport::{Transport, TransportError};

/// The TCP port the scanner listens on.
pub const DEFAULT_PORT: u16 = 1865;

/// Adds the scanner's port to an address that has none; surrounding spaces
/// (from a typed address) are dropped.
pub fn scanner_address(address: &str) -> String {
  let address = address.trim();
  if address.parse::<SocketAddr>().is_ok() {
    return address.to_string();
  }
  match address.parse::<IpAddr>() {
    Ok(IpAddr::V6(ip)) => format!("[{ip}]:{DEFAULT_PORT}"),
    Ok(IpAddr::V4(ip)) => format!("{ip}:{DEFAULT_PORT}"),
    Err(_) if address.contains(':') => address.to_string(),
    Err(_) => format!("{address}:{DEFAULT_PORT}"),
  }
}

const FRAME_HEADER_LENGTH: usize = 12;
const DATA_HEADER_LENGTH: u32 = 8;
const PASSTHROUGH: u16 = 0x2000;
const LOCK: u16 = 0x2100;
const UNLOCK: u16 = 0x2101;
const LOCK_PAYLOAD: [u8; 7] = [0x01, 0xA0, 0x04, 0x00, 0x00, 0x01, 0x2C];
const NEGATIVE_ACKNOWLEDGE: u8 = 0x15;

/// Encodes a frame header: `IS`, the frame kind, the header length and the
/// length of what follows.
pub fn encode_frame_header(kind: u16, length: u32) -> [u8; FRAME_HEADER_LENGTH] {
  let mut header = [0u8; FRAME_HEADER_LENGTH];
  header[0] = b'I';
  header[1] = b'S';
  header[2..4].copy_from_slice(&kind.to_be_bytes());
  header[4..6].copy_from_slice(&(FRAME_HEADER_LENGTH as u16).to_be_bytes());
  header[6..10].copy_from_slice(&length.to_be_bytes());
  header
}

/// Decodes a frame header and returns the length of the payload it announces.
pub fn decode_frame_header(header: &[u8; FRAME_HEADER_LENGTH]) -> Result<usize, TransportError> {
  if &header[..2] != b"IS" {
    return Err(TransportError::Framing(format!("header {header:02X?}")));
  }
  let length = u32::from_be_bytes([header[6], header[7], header[8], header[9]]);
  usize::try_from(length).map_err(|_| TransportError::Framing(format!("length {length}")))
}

/// Encodes a passthrough frame carrying an ESC/I-2 `request` and the length
/// of the reply we expect.
pub fn encode_passthrough(request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
  let request_length = frame_length(request.len())?;
  let reply_length = frame_length(reply_length)?;
  let mut frame = Vec::with_capacity(FRAME_HEADER_LENGTH + 8 + request.len());
  frame.extend_from_slice(&encode_frame_header(
    PASSTHROUGH,
    request_length + DATA_HEADER_LENGTH,
  ));
  frame.extend_from_slice(&request_length.to_be_bytes());
  frame.extend_from_slice(&reply_length.to_be_bytes());
  frame.extend_from_slice(request);
  Ok(frame)
}

fn frame_length(length: usize) -> Result<u32, TransportError> {
  u32::try_from(length)
    .map_err(|_| TransportError::Framing(format!("length {length} is too large")))
}

/// A scanner session over a byte stream (TCP in use, memory in tests). The
/// scanner is locked for us while the transport lives and unlocked on drop.
pub struct NetworkTransport<S: Read + Write> {
  stream: S,
}

impl NetworkTransport<TcpStream> {
  /// Connects to the scanner at `address` (`host:port`), waiting at most
  /// `timeout` for the connection and for each reply.
  pub fn connect(address: &str, timeout: Duration) -> Result<Self, TransportError> {
    let mut last_error = None;
    for socket_address in address.to_socket_addrs()? {
      match TcpStream::connect_timeout(&socket_address, timeout) {
        Ok(stream) => {
          stream.set_read_timeout(Some(timeout))?;
          stream.set_write_timeout(Some(timeout))?;
          return NetworkTransport::open(stream);
        }
        Err(error) => last_error = Some(error),
      }
    }
    Err(TransportError::Io(last_error.unwrap_or_else(|| {
      std::io::Error::new(
        std::io::ErrorKind::NotFound,
        format!("{address} resolves to no address"),
      )
    })))
  }
}

impl<S: Read + Write> NetworkTransport<S> {
  /// Reads the scanner's welcome frame and locks the scanner for this session.
  pub fn open(stream: S) -> Result<Self, TransportError> {
    let mut transport = NetworkTransport { stream };
    transport.read_frame()?;
    let mut lock = encode_frame_header(LOCK, LOCK_PAYLOAD.len() as u32).to_vec();
    lock.extend_from_slice(&LOCK_PAYLOAD);
    transport.stream.write_all(&lock)?;
    transport.stream.flush()?;
    let answer = transport.read_frame()?;
    if answer.first() == Some(&NEGATIVE_ACKNOWLEDGE) {
      return Err(TransportError::Refused);
    }
    Ok(transport)
  }

  fn read_frame(&mut self) -> Result<Vec<u8>, TransportError> {
    let mut header = [0u8; FRAME_HEADER_LENGTH];
    self.stream.read_exact(&mut header)?;
    let length = decode_frame_header(&header)?;
    let mut payload = vec![0u8; length];
    self.stream.read_exact(&mut payload)?;
    Ok(payload)
  }
}

impl<S: Read + Write> Transport for NetworkTransport<S> {
  /// The scanner answers every passthrough frame with a frame, an empty one
  /// when no reply is expected (a request block announcing parameters); it is
  /// read here so the next reply belongs to the next request.
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    self
      .stream
      .write_all(&encode_passthrough(request, reply_length)?)?;
    self.stream.flush()?;
    let reply = self.read_frame()?;
    if reply_length == 0 {
      return Ok(Vec::new());
    }
    Ok(reply)
  }
}

impl<S: Read + Write> Drop for NetworkTransport<S> {
  fn drop(&mut self) {
    let unlock = encode_frame_header(UNLOCK, 0);
    let _ = self
      .stream
      .write_all(&unlock)
      .and_then(|()| self.stream.flush());
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn the_scanner_port_is_added_to_an_address_without_one() {
    assert_eq!(scanner_address(" 192.168.223.1 "), "192.168.223.1:1865");
    assert_eq!(scanner_address("10.0.0.5:9000"), "10.0.0.5:9000");
    assert_eq!(scanner_address("fe80::1"), "[fe80::1]:1865");
    assert_eq!(scanner_address("scanner.local"), "scanner.local:1865");
  }

  #[test]
  fn a_frame_header_starts_with_is_and_carries_the_length() {
    assert_eq!(
      encode_frame_header(0x2000, 0x0102_0304),
      [
        b'I', b'S', 0x20, 0x00, 0x00, 0x0C, 0x01, 0x02, 0x03, 0x04, 0, 0
      ]
    );
  }

  #[test]
  fn a_frame_header_decodes_to_its_payload_length() {
    let header = encode_frame_header(0xA000, 64);

    assert_eq!(decode_frame_header(&header).ok(), Some(64));
  }

  #[test]
  fn a_header_without_is_is_refused() {
    let header = *b"HTTP/1.1 200";

    assert!(matches!(
      decode_frame_header(&header),
      Err(TransportError::Framing(_))
    ));
  }

  #[test]
  fn a_read_only_passthrough_has_an_empty_request() {
    let frame = encode_passthrough(&[], 4096).unwrap_or_default();

    assert_eq!(
      frame,
      [
        b'I', b'S', 0x20, 0, 0, 0x0C, 0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0x10, 0x00
      ]
    );
  }
}
