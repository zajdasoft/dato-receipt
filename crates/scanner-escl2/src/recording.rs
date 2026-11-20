//! Recording a real exchange and replaying it without the scanner.
//!
//! The recording is text, two lines per exchange:
//! `> <request in hex> <reply length>` and `< <reply in hex>`; `-` stands for
//! no bytes. Image data is recorded too, so a recording of a real receipt
//! must have its image bytes replaced before it is committed as a fixture.

use std::collections::VecDeque;
use std::io::Write;

use thiserror::Error;

use crate::transport::{Transport, TransportError};

/// Problems reading a recording.
#[derive(Debug, Error, PartialEq, Eq)]
pub enum RecordingError {
  #[error("line {line}: {problem}")]
  Malformed { line: usize, problem: String },
}

/// One recorded request and the scanner's reply.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Exchange {
  pub request: Vec<u8>,
  pub reply_length: usize,
  pub reply: Vec<u8>,
}

/// Wraps a transport and writes every exchange to `writer`.
pub struct RecordingTransport<T: Transport, W: Write> {
  inner: T,
  writer: W,
}

impl<T: Transport, W: Write> RecordingTransport<T, W> {
  pub fn new(inner: T, writer: W) -> Self {
    RecordingTransport { inner, writer }
  }

  /// The wrapped transport.
  pub fn into_inner(self) -> T {
    self.inner
  }
}

impl<T: Transport, W: Write> Transport for RecordingTransport<T, W> {
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    let reply = self.inner.exchange(request, reply_length)?;
    writeln!(self.writer, "> {} {reply_length}", encode_hex(request))?;
    writeln!(self.writer, "< {}", encode_hex(&reply))?;
    self.writer.flush()?;
    Ok(reply)
  }
}

/// Replays recorded exchanges, refusing any request that differs.
#[derive(Debug, Clone)]
pub struct ScriptedTransport {
  exchanges: VecDeque<Exchange>,
}

impl ScriptedTransport {
  pub fn new(exchanges: Vec<Exchange>) -> Self {
    ScriptedTransport {
      exchanges: exchanges.into(),
    }
  }

  /// Reads a recording written by [`RecordingTransport`].
  pub fn from_recording(text: &str) -> Result<Self, RecordingError> {
    Ok(ScriptedTransport::new(parse_recording(text)?))
  }

  /// Whether every exchange has been replayed.
  pub fn is_finished(&self) -> bool {
    self.exchanges.is_empty()
  }
}

impl Transport for ScriptedTransport {
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    let next = self
      .exchanges
      .pop_front()
      .ok_or(TransportError::Exhausted)?;
    if next.request != request || next.reply_length != reply_length {
      return Err(TransportError::Unexpected {
        expected: format!("{} {}", encode_hex(&next.request), next.reply_length),
        received: format!("{} {reply_length}", encode_hex(request)),
      });
    }
    Ok(next.reply)
  }
}

/// Parses a recording into its exchanges.
pub fn parse_recording(text: &str) -> Result<Vec<Exchange>, RecordingError> {
  let mut exchanges = Vec::new();
  let mut lines = text
    .lines()
    .enumerate()
    .filter(|(_, line)| !line.trim().is_empty());
  while let Some((index, request_line)) = lines.next() {
    let malformed = |line: usize, problem: &str| RecordingError::Malformed {
      line: line + 1,
      problem: problem.to_string(),
    };
    let mut parts = request_line
      .strip_prefix("> ")
      .ok_or_else(|| malformed(index, "expected a request line starting with '> '"))?
      .split(' ');
    let request = parts
      .next()
      .and_then(decode_hex)
      .ok_or_else(|| malformed(index, "request is not hexadecimal"))?;
    let reply_length = parts
      .next()
      .and_then(|length| length.parse().ok())
      .ok_or_else(|| malformed(index, "reply length is missing"))?;
    let (reply_index, reply_line) = lines
      .next()
      .ok_or_else(|| malformed(index, "the reply line is missing"))?;
    let reply = reply_line
      .strip_prefix("< ")
      .and_then(decode_hex)
      .ok_or_else(|| malformed(reply_index, "expected a reply line '< <hex>'"))?;
    exchanges.push(Exchange {
      request,
      reply_length,
      reply,
    });
  }
  Ok(exchanges)
}

fn encode_hex(bytes: &[u8]) -> String {
  if bytes.is_empty() {
    return "-".to_string();
  }
  bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

fn decode_hex(text: &str) -> Option<Vec<u8>> {
  let text = text.trim();
  if text == "-" {
    return Some(Vec::new());
  }
  if text.len() % 2 != 0 {
    return None;
  }
  (0..text.len())
    .step_by(2)
    .map(|index| u8::from_str_radix(text.get(index..index + 2)?, 16).ok())
    .collect()
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn hex_round_trips_and_dash_means_empty() {
    assert_eq!(encode_hex(&[0x1C, 0x58]), "1c58");
    assert_eq!(decode_hex("1c58"), Some(vec![0x1C, 0x58]));
    assert_eq!(encode_hex(&[]), "-");
    assert_eq!(decode_hex("-"), Some(Vec::new()));
    assert_eq!(decode_hex("1c5"), None);
    assert_eq!(decode_hex("zz"), None);
  }

  #[test]
  fn a_recording_parses_into_exchanges() {
    let exchanges = parse_recording("> 1c58 1\n< 06\n\n> - 4\n< 64617461\n");

    assert_eq!(
      exchanges,
      Ok(vec![
        Exchange {
          request: vec![0x1C, 0x58],
          reply_length: 1,
          reply: vec![0x06]
        },
        Exchange {
          request: Vec::new(),
          reply_length: 4,
          reply: b"data".to_vec()
        },
      ])
    );
  }

  #[test]
  fn a_recording_without_a_reply_line_is_malformed() {
    let result = parse_recording("> 1c58 1\n");

    assert_eq!(
      result,
      Err(RecordingError::Malformed {
        line: 1,
        problem: "the reply line is missing".to_string()
      })
    );
  }

  #[test]
  fn the_recorder_writes_what_the_scripted_transport_reads() {
    let script = ScriptedTransport::new(vec![Exchange {
      request: b"STATx0000000".to_vec(),
      reply_length: 64,
      reply: b"STATx0000000".to_vec(),
    }]);
    let mut written = Vec::new();
    let mut recorder = RecordingTransport::new(script, &mut written);

    let reply = recorder.exchange(b"STATx0000000", 64).ok();

    assert_eq!(reply.as_deref(), Some(&b"STATx0000000"[..]));
    let text = String::from_utf8(written).unwrap_or_default();
    assert_eq!(
      parse_recording(&text).map(|exchanges| exchanges.len()),
      Ok(1)
    );
  }

  #[test]
  fn the_scripted_transport_refuses_a_different_request() {
    let mut script = ScriptedTransport::new(vec![Exchange {
      request: b"INFOx0000000".to_vec(),
      reply_length: 64,
      reply: Vec::new(),
    }]);

    assert!(matches!(
      script.exchange(b"CAPAx0000000", 64),
      Err(TransportError::Unexpected { .. })
    ));
    assert!(matches!(
      script.exchange(b"CAPAx0000000", 64),
      Err(TransportError::Exhausted)
    ));
  }
}
