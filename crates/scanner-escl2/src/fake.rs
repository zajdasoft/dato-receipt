//! A fake scanner for tests: answers ESC/I-2 requests the way the DS-80W
//! was observed to (`docs/spikes/2026-11-20-ds80w-network.md`), so the
//! session can be proven without hardware (R4).

use std::collections::{HashMap, VecDeque};

use crate::message::{BLOCK_HEADER_LENGTH, REPLY_BLOCK_LENGTH};
use crate::transport::{Transport, TransportError};

const ACKNOWLEDGE: u8 = 0x06;
const LOCK_REQUEST: [u8; 2] = [0x1C, b'X'];

/// `INFO` data as the DS-80W reported it in the spike.
pub const DS80W_INFORMATION: &str = "#PRDh006DS-80W#ADFTYPEFEED#ADFFORDPF1N#ADFPREF#ADFALGNLEFT#ADFASCN#ADFRCVR\
#ADFAREAi0000850i0001400#ADFAMINi0000200i0000200#ADFAMAXi0000850i0007200#ADFRESOi0000600#---";
/// `CAPA` data as the DS-80W reported it in the spike.
pub const DS80W_CAPABILITIES: &str =
  "#COLLISTM001M008C024#FMTLISTJPG #JPGRANGd001d100#RSMLISTd200d300d400d600#---";

/// The `STAT` data block of the DS-80W with an empty feeder: the state is in
/// the data block, not in the reply block (recorded on the scanner's Wi-Fi,
/// 2026-12-06).
const FEEDER_EMPTY: &[u8; 12] = b"#ERRADF PE  ";

/// A page the fake scanner will deliver: the JPEG stream as sent and the
/// size it reports at page end, in pixels.
#[derive(Debug, Clone)]
pub struct FakePage {
  pub jpeg: Vec<u8>,
  pub width: u32,
  pub height: u32,
}

/// A scanner that answers from memory.
#[derive(Debug, Clone)]
pub struct FakeScanner {
  information: String,
  capabilities: String,
  empty_polls: usize,
  pages: VecDeque<FakePage>,
  chunk_size: usize,
  scan_error: Option<String>,
  current_page: Option<(FakePage, usize)>,
  pending_parameters: bool,
  pending_data: Option<Vec<u8>>,
  parameters: Option<Vec<u8>>,
  commands: Vec<String>,
  status_polls: usize,
  busy: HashMap<String, usize>,
  busy_data: Vec<u8>,
  status_in_data: bool,
}

impl FakeScanner {
  /// A DS-80W with no paper in the feeder.
  pub fn ds80w() -> Self {
    FakeScanner {
      information: DS80W_INFORMATION.to_string(),
      capabilities: DS80W_CAPABILITIES.to_string(),
      empty_polls: 0,
      status_in_data: false,
      pages: VecDeque::new(),
      chunk_size: 262_144,
      scan_error: None,
      current_page: None,
      pending_parameters: false,
      pending_data: None,
      parameters: None,
      commands: Vec::new(),
      status_polls: 0,
      busy: HashMap::new(),
      busy_data: Vec::new(),
    }
  }

  /// Reports an empty feeder for the first `polls` status requests.
  pub fn with_empty_polls(mut self, polls: usize) -> Self {
    self.empty_polls = polls;
    self
  }

  /// Answers the next `times` requests of `code` (e.g. `PARA`) with
  /// `#nrdBUSY`, as the DS-80W does for a moment. For `STAT` the busy answers
  /// come after the empty polls: the scanner is pulling in the sheet.
  pub fn with_busy(mut self, code: &str, times: usize) -> Self {
    self.busy.insert(code.to_string(), times);
    self
  }

  /// Sends `data` as a data block with every `#nrdBUSY` reply (#28).
  pub fn with_busy_data(mut self, data: &[u8]) -> Self {
    self.busy_data = data.to_vec();
    self
  }

  /// Answers `STAT` as the ES-50 does over USB: the tokens in the data block
  /// and none in the reply block.
  pub fn with_status_in_data(mut self) -> Self {
    self.status_in_data = true;
    self
  }

  /// Puts a page in the feeder.
  pub fn with_page(mut self, page: FakePage) -> Self {
    self.pages.push_back(page);
    self
  }

  /// Splits image data into chunks of `size` bytes.
  pub fn with_chunk_size(mut self, size: usize) -> Self {
    self.chunk_size = size.max(1);
    self
  }

  /// Fails the scan with `error` (e.g. `ADF PJ ` for a paper jam).
  pub fn with_scan_error(mut self, error: &str) -> Self {
    self.scan_error = Some(error.to_string());
    self
  }

  /// The parameter block of the last `PARA` request.
  pub fn parameters(&self) -> Option<&[u8]> {
    self.parameters.as_deref()
  }

  /// The four-letter codes of the requests received, in order.
  pub fn commands(&self) -> &[String] {
    &self.commands
  }

  /// How many times the feeder state was asked for.
  pub fn status_polls(&self) -> usize {
    self.status_polls
  }

  fn answer(&mut self, request: &[u8]) -> Result<Vec<u8>, TransportError> {
    if request == LOCK_REQUEST {
      return Ok(vec![ACKNOWLEDGE]);
    }
    if request.is_empty() {
      return self
        .pending_data
        .take()
        .ok_or_else(|| TransportError::Framing("data requested but none announced".to_string()));
    }
    if let Some(unread) = &self.pending_data {
      // On the wire the unread data block would be read as the next reply.
      return Err(TransportError::Framing(format!(
        "a request while {} announced data bytes are unread",
        unread.len()
      )));
    }
    if self.pending_parameters {
      self.pending_parameters = false;
      self.parameters = Some(request.to_vec());
      if self.take_busy("PARA") {
        return Ok(self.busy_reply("PARA"));
      }
      return Ok(reply_block("PARA", 0, "#nrdNONE#parOK  #---"));
    }
    let code = String::from_utf8_lossy(&request[..request.len().min(4)]).into_owned();
    self.commands.push(code.clone());
    if !matches!(code.as_str(), "STAT" | "PARA") && self.take_busy(&code) {
      return Ok(self.busy_reply(&code));
    }
    match code.as_str() {
      "INFO" => Ok(self.with_data("INFO", self.information.clone().into_bytes(), "")),
      "CAPA" => Ok(self.with_data("CAPA", self.capabilities.clone().into_bytes(), "")),
      "STAT" => Ok(self.status()),
      "PARA" => {
        self.pending_parameters = true;
        Ok(Vec::new())
      }
      "TRDT" => {
        self.current_page = self.pages.pop_front().map(|page| (page, 0));
        Ok(reply_block("TRDT", 0, ""))
      }
      "IMG " => Ok(self.image()),
      "FIN " | "CAN " => Ok(reply_block(&code, 0, "")),
      _ => Ok(reply_block("UNKN", 0, "")),
    }
  }

  fn with_data(&mut self, code: &str, data: Vec<u8>, tokens: &str) -> Vec<u8> {
    let block = reply_block(code, data.len(), tokens);
    self.pending_data = Some(data);
    block
  }

  fn busy_reply(&mut self, code: &str) -> Vec<u8> {
    if self.busy_data.is_empty() {
      return reply_block(code, 0, "#nrdBUSY#---");
    }
    self.with_data(code, self.busy_data.clone(), "#nrdBUSY#---")
  }

  fn take_busy(&mut self, code: &str) -> bool {
    match self.busy.get_mut(code) {
      Some(times) if *times > 0 => {
        *times -= 1;
        true
      }
      _ => false,
    }
  }

  fn status(&mut self) -> Vec<u8> {
    self.status_polls += 1;
    if self.empty_polls == 0 && self.take_busy("STAT") {
      return self.busy_reply("STAT");
    }
    let empty = if self.empty_polls > 0 {
      self.empty_polls -= 1;
      true
    } else {
      self.pages.is_empty() && self.scan_error.is_none()
    };
    if self.status_in_data {
      if empty {
        return self.with_data("STAT", b"#ERRADF PE ".to_vec(), "");
      }
      return reply_block("STAT", 0, "");
    }
    if empty {
      return self.with_data("STAT", FEEDER_EMPTY.to_vec(), "#nrdNONE#---");
    }
    reply_block("STAT", 0, "#nrdNONE#---")
  }

  fn image(&mut self) -> Vec<u8> {
    if let Some(error) = self.scan_error.clone() {
      return reply_block("IMG ", 0, &format!("#err{error}"));
    }
    let Some((page, offset)) = self.current_page.take() else {
      return reply_block("IMG ", 0, "#errADF PE ");
    };
    let end = (offset + self.chunk_size).min(page.jpeg.len());
    let chunk = page.jpeg[offset..end].to_vec();
    if end < page.jpeg.len() {
      self.current_page = Some((page, end));
      return self.with_data("IMG ", chunk, "#typIMGA");
    }
    let tokens = format!("#typIMGA#peni{:07}i{:07}#lftd000", page.width, page.height);
    self.with_data("IMG ", chunk, &tokens)
  }
}

impl Transport for FakeScanner {
  fn exchange(&mut self, request: &[u8], _reply_length: usize) -> Result<Vec<u8>, TransportError> {
    self.answer(request)
  }
}

fn reply_block(code: &str, data_length: usize, tokens: &str) -> Vec<u8> {
  let mut block = format!("{code}x{data_length:07X}{tokens}").into_bytes();
  block.resize(
    REPLY_BLOCK_LENGTH.max(BLOCK_HEADER_LENGTH + tokens.len()),
    0,
  );
  block
}

/// Rewrites the height in a JPEG frame header, as the scanner declares the
/// requested height while sending only as many rows as the paper had.
pub fn declare_jpeg_height(jpeg: &[u8], height: u32) -> Option<Vec<u8>> {
  let height = u16::try_from(height).ok()?;
  let mut bytes = jpeg.to_vec();
  let mut position = 2;
  while position + 4 <= bytes.len() {
    if bytes[position] != 0xFF {
      return None;
    }
    let marker = bytes[position + 1];
    if matches!(marker, 0xC0..=0xC2) {
      let height_bytes = height.to_be_bytes();
      *bytes.get_mut(position + 5)? = height_bytes[0];
      *bytes.get_mut(position + 6)? = height_bytes[1];
      return Some(bytes);
    }
    let length = usize::from(u16::from_be_bytes([
      bytes[position + 2],
      bytes[position + 3],
    ]));
    position += 2 + length;
  }
  None
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn the_feeder_is_empty_for_the_requested_polls() {
    let mut scanner = FakeScanner::ds80w()
      .with_empty_polls(1)
      .with_page(FakePage {
        jpeg: vec![0xFF, 0xD8],
        width: 1,
        height: 1,
      });

    let first = scanner.exchange(b"STATx0000000", 64).unwrap_or_default();
    let first_data = scanner.exchange(&[], 12).unwrap_or_default();
    let second = scanner.exchange(b"STATx0000000", 64).unwrap_or_default();

    assert!(first.starts_with(b"STATx000000C#nrdNONE#---"));
    assert_eq!(first_data, FEEDER_EMPTY);
    assert!(second.starts_with(b"STATx0000000#nrdNONE#---"));
    assert_eq!(scanner.status_polls(), 2);
  }

  #[test]
  fn the_declared_height_is_rewritten_in_the_frame_header() {
    let jpeg = [
      0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xC0, 0x00, 0x0B, 0x08, 0x00, 0x10,
      0x00, 0x20, 0x01,
    ];

    let rewritten = declare_jpeg_height(&jpeg, 0x1234).unwrap_or_default();

    assert_eq!(&rewritten[13..15], &[0x12, 0x34]);
  }
}
