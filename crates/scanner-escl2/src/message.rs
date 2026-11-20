//! ESC/I-2 messages: the 12-byte request block, the reply block with its
//! announced data length, and the `#`-tagged tokens both carry.

use thiserror::Error;

/// Length of a request block and of a reply header.
pub const BLOCK_HEADER_LENGTH: usize = 12;
/// Length of the reply block the scanner sends for every request.
pub const REPLY_BLOCK_LENGTH: usize = 64;

/// Problems found while decoding a scanner message.
#[derive(Debug, Error, PartialEq, Eq)]
pub enum MessageError {
  #[error("reply is {0} bytes, shorter than a block header")]
  ShortReply(usize),
  #[error("reply answers {received:?} instead of {expected:?}")]
  UnexpectedReply { expected: String, received: String },
  #[error("reply header {0:?} carries no readable data length")]
  BadLength(String),
  #[error("value {0} does not fit the protocol's number format")]
  NumberTooLarge(u32),
}

/// A request the scanner understands, named by its four-letter code.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Command {
  Information,
  Capabilities,
  Status,
  Parameters,
  TransferData,
  Image,
  Finish,
  Cancel,
}

impl Command {
  /// The four-letter code on the wire.
  pub fn code(self) -> &'static str {
    match self {
      Command::Information => "INFO",
      Command::Capabilities => "CAPA",
      Command::Status => "STAT",
      Command::Parameters => "PARA",
      Command::TransferData => "TRDT",
      Command::Image => "IMG ",
      Command::Finish => "FIN ",
      Command::Cancel => "CAN ",
    }
  }
}

/// Encodes a request block: the command code, `x` and the length of the
/// parameter block that follows, in seven hexadecimal digits.
pub fn encode_request(command: Command, parameter_length: usize) -> Vec<u8> {
  format!("{}x{:07X}", command.code(), parameter_length).into_bytes()
}

/// One `#`-tagged item: a three-character code and its raw value.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Token {
  pub code: String,
  pub value: Vec<u8>,
}

impl Token {
  /// The value as text, trailing spaces kept.
  pub fn text(&self) -> String {
    String::from_utf8_lossy(&self.value).into_owned()
  }
}

/// A decoded reply block: which command it answers, how many data bytes the
/// scanner holds for us, and the tokens in the block itself.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Reply {
  pub code: String,
  pub data_length: usize,
  pub tokens: Vec<Token>,
}

impl Reply {
  /// The first token with `code`, if any.
  pub fn token(&self, code: &str) -> Option<&Token> {
    self.tokens.iter().find(|token| token.code == code)
  }
}

/// Decodes a reply block and checks it answers `command`.
pub fn decode_reply(command: Command, block: &[u8]) -> Result<Reply, MessageError> {
  if block.len() < BLOCK_HEADER_LENGTH {
    return Err(MessageError::ShortReply(block.len()));
  }
  let header = String::from_utf8_lossy(&block[..BLOCK_HEADER_LENGTH]).into_owned();
  let code = String::from_utf8_lossy(&block[..4]).into_owned();
  if code != command.code() {
    return Err(MessageError::UnexpectedReply {
      expected: command.code().to_string(),
      received: code,
    });
  }
  if block[4] != b'x' {
    return Err(MessageError::BadLength(header));
  }
  let data_length = std::str::from_utf8(&block[5..BLOCK_HEADER_LENGTH])
    .ok()
    .and_then(|digits| usize::from_str_radix(digits, 16).ok())
    .ok_or_else(|| MessageError::BadLength(header.clone()))?;
  Ok(Reply {
    code,
    data_length,
    tokens: parse_tokens(&block[BLOCK_HEADER_LENGTH..]),
  })
}

/// Splits a block into tokens. A token runs from `#` and its three-character
/// code to the next `#` or zero byte; a binary value (`h` and three
/// hexadecimal digits of length) runs exactly that many bytes. `#---` ends
/// the block.
pub fn parse_tokens(block: &[u8]) -> Vec<Token> {
  let mut tokens = Vec::new();
  let mut position = 0;
  while let Some(offset) = block[position..].iter().position(|&byte| byte == b'#') {
    let start = position + offset;
    if start + 4 > block.len() {
      break;
    }
    let code = String::from_utf8_lossy(&block[start + 1..start + 4]).into_owned();
    if code == "---" {
      break;
    }
    let value_start = start + 4;
    let value_end = binary_value_end(block, value_start).unwrap_or_else(|| {
      block[value_start..]
        .iter()
        .position(|&byte| byte == b'#' || byte == 0)
        .map_or(block.len(), |length| value_start + length)
    });
    tokens.push(Token {
      code,
      value: block[value_start..value_end].to_vec(),
    });
    position = value_end;
  }
  tokens
}

fn binary_value_end(block: &[u8], value_start: usize) -> Option<usize> {
  let header = block.get(value_start..value_start + 4)?;
  if header[0] != b'h' {
    return None;
  }
  let length = usize::from_str_radix(std::str::from_utf8(&header[1..]).ok()?, 16).ok()?;
  Some((value_start + 4 + length).min(block.len()))
}

/// Decodes a run of typed numbers: `d` + 3 decimal digits, `i` + 7 decimal
/// digits, `x` + 7 hexadecimal digits, `h` + 3 hexadecimal digits. Returns
/// `None` if anything else is in the way.
pub fn decode_numbers(value: &[u8]) -> Option<Vec<u32>> {
  let mut numbers = Vec::new();
  let mut rest = value;
  while !rest.is_empty() {
    let (digits, radix) = match rest[0] {
      b'd' => (3, 10),
      b'i' => (7, 10),
      b'x' => (7, 16),
      b'h' => (3, 16),
      _ => return None,
    };
    let text = std::str::from_utf8(rest.get(1..1 + digits)?).ok()?;
    numbers.push(u32::from_str_radix(text, radix).ok()?);
    rest = &rest[1 + digits..];
  }
  Some(numbers)
}

/// Decodes a binary text value (`h` + length + bytes) with trailing spaces
/// trimmed.
pub fn decode_text(value: &[u8]) -> Option<String> {
  let header = value.get(..4)?;
  if header[0] != b'h' {
    return None;
  }
  let length = usize::from_str_radix(std::str::from_utf8(&header[1..]).ok()?, 16).ok()?;
  let bytes = value.get(4..4 + length).unwrap_or(&value[4..]);
  Some(String::from_utf8_lossy(bytes).trim_end().to_string())
}

/// Encodes a number in the shortest form the protocol accepts: `d` and three
/// digits up to 999, `i` and seven digits beyond.
pub fn encode_number(value: u32) -> Result<String, MessageError> {
  if value <= 999 {
    Ok(format!("d{value:03}"))
  } else {
    encode_integer(value)
  }
}

/// Encodes a number as `i` and seven decimal digits.
pub fn encode_integer(value: u32) -> Result<String, MessageError> {
  if value > 9_999_999 {
    return Err(MessageError::NumberTooLarge(value));
  }
  Ok(format!("i{value:07}"))
}

#[cfg(test)]
mod tests {
  use super::*;

  fn reply_block(header: &str, tokens: &str) -> Vec<u8> {
    let mut block = format!("{header}{tokens}").into_bytes();
    block.resize(REPLY_BLOCK_LENGTH, 0);
    block
  }

  #[test]
  fn a_request_carries_the_code_and_the_parameter_length_in_hexadecimal() {
    assert_eq!(encode_request(Command::Information, 0), b"INFOx0000000");
    assert_eq!(encode_request(Command::Parameters, 0x1A3), b"PARAx00001A3");
    assert_eq!(encode_request(Command::Image, 0), b"IMG x0000000");
  }

  #[test]
  fn a_reply_announces_the_data_that_follows() {
    let reply =
      decode_reply(Command::Image, &reply_block("IMG x0040000", "#pen")).expect("decodes");

    assert_eq!(reply.data_length, 0x40000);
    assert_eq!(reply.code, "IMG ");
  }

  #[test]
  fn a_reply_to_another_command_is_refused() {
    let result = decode_reply(Command::Information, &reply_block("UNKNx0000000", ""));

    assert_eq!(
      result,
      Err(MessageError::UnexpectedReply {
        expected: "INFO".to_string(),
        received: "UNKN".to_string()
      })
    );
  }

  #[test]
  fn a_short_or_lengthless_reply_is_refused() {
    assert_eq!(
      decode_reply(Command::Status, b"STAT"),
      Err(MessageError::ShortReply(4))
    );
    assert!(matches!(
      decode_reply(Command::Status, &reply_block("STATxzz00000", "")),
      Err(MessageError::BadLength(_))
    ));
  }

  #[test]
  fn tokens_split_at_hash_and_stop_at_the_terminator() {
    let tokens = parse_tokens(b"#ADFTYPEFEED#ADFAREAi0000850i0001400#ERRADF PE #---#XXXignored");

    let pairs: Vec<(String, String)> = tokens
      .iter()
      .map(|token| (token.code.clone(), token.text()))
      .collect();
    assert_eq!(
      pairs,
      vec![
        ("ADF".to_string(), "TYPEFEED".to_string()),
        ("ADF".to_string(), "AREAi0000850i0001400".to_string()),
        ("ERR".to_string(), "ADF PE ".to_string()),
      ]
    );
  }

  #[test]
  fn tokens_stop_at_zero_padding() {
    let tokens = parse_tokens(b"#pen\0\0\0#");

    assert_eq!(
      tokens,
      vec![Token {
        code: "pen".to_string(),
        value: Vec::new()
      }]
    );
  }

  #[test]
  fn a_binary_value_may_contain_a_hash() {
    let tokens = parse_tokens(b"#PRDh004A#B #VERh002OK");

    assert_eq!(tokens[0].value, b"h004A#B ");
    assert_eq!(decode_text(&tokens[0].value), Some("A#B".to_string()));
    assert_eq!(tokens[1].code, "VER");
  }

  #[test]
  fn typed_numbers_decode_in_sequence() {
    assert_eq!(decode_numbers(b"i0000850i0007200"), Some(vec![850, 7200]));
    assert_eq!(decode_numbers(b"d001d100"), Some(vec![1, 100]));
    assert_eq!(decode_numbers(b"d696i0002347"), Some(vec![696, 2347]));
    assert_eq!(decode_numbers(b"x00000FFh010"), Some(vec![255, 16]));
    assert_eq!(decode_numbers(b"i00008"), None);
    assert_eq!(decode_numbers(b"AREA"), None);
  }

  #[test]
  fn numbers_encode_short_when_they_fit() {
    assert_eq!(encode_number(90), Ok("d090".to_string()));
    assert_eq!(encode_number(1200), Ok("i0001200".to_string()));
    assert_eq!(encode_integer(21_600), Ok("i0021600".to_string()));
    assert_eq!(
      encode_integer(10_000_000),
      Err(MessageError::NumberTooLarge(10_000_000))
    );
  }
}
