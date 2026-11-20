//! What the scanner says it can do, read from its `INFO` and `CAPA` replies.
//! Nothing here is assumed about a model; every limit comes from a token.

use crate::message::{Token, decode_numbers, decode_text};

/// A size in hundredths of an inch, the unit the scanner reports areas in.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Size {
  pub width: u32,
  pub height: u32,
}

impl Size {
  /// The size in pixels at `resolution` dots per inch.
  pub fn in_pixels(self, resolution: u32) -> Size {
    Size {
      width: self.width * resolution / 100,
      height: self.height * resolution / 100,
    }
  }
}

/// Where the feeder places paper across its width.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Alignment {
  Left,
  Center,
  Right,
}

/// An image transfer format the scanner offers.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TransferFormat {
  Jpeg,
  Raw,
  Other(String),
}

/// An inclusive range of values.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ValueRange {
  pub minimum: u32,
  pub maximum: u32,
}

impl ValueRange {
  /// Whether `value` lies in the range.
  pub fn contains(self, value: u32) -> bool {
    (self.minimum..=self.maximum).contains(&value)
  }
}

/// The resolutions the scanner accepts, as it lists them.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Resolutions {
  List(Vec<u32>),
  Range(ValueRange),
}

impl Resolutions {
  /// Whether the scanner accepts `resolution`.
  pub fn accepts(&self, resolution: u32) -> bool {
    match self {
      Resolutions::List(values) => values.contains(&resolution),
      Resolutions::Range(range) => range.contains(resolution),
    }
  }
}

/// The automatic document feeder.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct FeederCapabilities {
  /// The standard area (`AREA`).
  pub area: Option<Size>,
  /// The smallest paper (`AMIN`).
  pub minimum: Option<Size>,
  /// The largest paper, long paper included (`AMAX`).
  pub maximum: Option<Size>,
  pub alignment: Option<Alignment>,
  /// The feeder reports it can scan on its own when paper is inserted (`ASCN`).
  pub auto_scan: bool,
  /// The feeder pulls paper in when it is inserted (`PREF`).
  pub pre_feed: bool,
}

impl FeederCapabilities {
  /// The largest area a scan may request: `AMAX`, or `AREA` when the scanner
  /// reports no maximum.
  pub fn largest_area(&self) -> Option<Size> {
    self.maximum.or(self.area)
  }
}

/// Everything read from the scanner that a scan depends on.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Capabilities {
  pub product: Option<String>,
  pub feeder: Option<FeederCapabilities>,
  pub formats: Vec<TransferFormat>,
  pub jpeg_quality: Option<ValueRange>,
  pub resolutions: Option<Resolutions>,
  /// Colour modes as listed, e.g. `M008` for 8-bit gray.
  pub color_modes: Vec<String>,
}

impl Capabilities {
  /// Builds the capabilities from the tokens of the `INFO` and `CAPA` replies.
  pub fn from_tokens(information: &[Token], capabilities: &[Token]) -> Capabilities {
    let mut result = Capabilities::default();
    for token in information {
      match token.code.as_str() {
        "PRD" => result.product = decode_text(&token.value),
        "ADF" => read_feeder_token(
          result
            .feeder
            .get_or_insert_with(FeederCapabilities::default),
          &token.value,
        ),
        _ => {}
      }
    }
    for token in capabilities {
      let (subcode, rest) = split_subcode(&token.value);
      match (token.code.as_str(), subcode) {
        ("FMT", "LIST") => {
          result.formats = list_entries(rest)
            .into_iter()
            .map(transfer_format)
            .collect()
        }
        ("JPG", "RANG") => result.jpeg_quality = range(rest),
        ("RSM", "LIST") => result.resolutions = decode_numbers(rest).map(Resolutions::List),
        ("RSM", "RANG") => result.resolutions = range(rest).map(Resolutions::Range),
        ("COL", "LIST") => result.color_modes = list_entries(rest),
        _ => {}
      }
    }
    result
  }
}

fn read_feeder_token(feeder: &mut FeederCapabilities, value: &[u8]) {
  let (subcode, rest) = split_subcode(value);
  match (subcode, rest) {
    ("AREA", numbers) => feeder.area = size(numbers),
    ("AMIN", numbers) => feeder.minimum = size(numbers),
    ("AMAX", numbers) => feeder.maximum = size(numbers),
    ("ASCN", []) => feeder.auto_scan = true,
    ("PREF", []) => feeder.pre_feed = true,
    ("ALGN", b"LEFT") => feeder.alignment = Some(Alignment::Left),
    ("ALGN", b"CNTR") => feeder.alignment = Some(Alignment::Center),
    ("ALGN", b"RIGT") => feeder.alignment = Some(Alignment::Right),
    _ => {}
  }
}

fn split_subcode(value: &[u8]) -> (&str, &[u8]) {
  match value
    .get(..4)
    .and_then(|subcode| std::str::from_utf8(subcode).ok())
  {
    Some(subcode) => (subcode, &value[4..]),
    None => ("", value),
  }
}

fn size(numbers: &[u8]) -> Option<Size> {
  match decode_numbers(numbers)?.as_slice() {
    [width, height] => Some(Size {
      width: *width,
      height: *height,
    }),
    _ => None,
  }
}

fn range(numbers: &[u8]) -> Option<ValueRange> {
  match decode_numbers(numbers)?.as_slice() {
    [minimum, maximum] => Some(ValueRange {
      minimum: *minimum,
      maximum: *maximum,
    }),
    _ => None,
  }
}

fn list_entries(rest: &[u8]) -> Vec<String> {
  rest
    .chunks(4)
    .map(|entry| String::from_utf8_lossy(entry).trim_end().to_string())
    .filter(|entry| !entry.is_empty())
    .collect()
}

fn transfer_format(entry: String) -> TransferFormat {
  match entry.as_str() {
    "JPG" => TransferFormat::Jpeg,
    "RAW" => TransferFormat::Raw,
    _ => TransferFormat::Other(entry),
  }
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::message::parse_tokens;

  #[test]
  fn feeder_areas_flags_and_alignment_come_from_information() {
    let information = parse_tokens(
      b"#PRDh006DS-80W#ADFTYPEFEED#ADFPREF#ADFALGNLEFT#ADFASCN#ADFAREAi0000850i0001400#ADFAMINi0000200i0000200#ADFAMAXd850i0007200",
    );

    let capabilities = Capabilities::from_tokens(&information, &[]);

    assert_eq!(capabilities.product.as_deref(), Some("DS-80W"));
    let feeder = capabilities.feeder.unwrap_or_default();
    assert_eq!(
      feeder.area,
      Some(Size {
        width: 850,
        height: 1400
      })
    );
    assert_eq!(
      feeder.minimum,
      Some(Size {
        width: 200,
        height: 200
      })
    );
    assert_eq!(
      feeder.maximum,
      Some(Size {
        width: 850,
        height: 7200
      })
    );
    assert_eq!(feeder.alignment, Some(Alignment::Left));
    assert!(feeder.auto_scan && feeder.pre_feed);
  }

  #[test]
  fn a_scanner_without_a_feeder_has_none() {
    let capabilities = Capabilities::from_tokens(&parse_tokens(b"#FB AREAi0000850i0001169"), &[]);

    assert_eq!(capabilities.feeder, None);
  }

  #[test]
  fn the_largest_area_falls_back_to_the_standard_area() {
    let feeder = FeederCapabilities {
      area: Some(Size {
        width: 850,
        height: 1400,
      }),
      ..FeederCapabilities::default()
    };

    assert_eq!(
      feeder.largest_area(),
      Some(Size {
        width: 850,
        height: 1400
      })
    );
  }

  #[test]
  fn formats_quality_resolutions_and_colours_come_from_capabilities() {
    let tokens = parse_tokens(
      b"#ADFDPLX#FMTLISTJPG RAW #JPGRANGd001d100#RSMLISTd200d300i0001200#COLLISTM001M008C024",
    );

    let capabilities = Capabilities::from_tokens(&[], &tokens);

    assert_eq!(
      capabilities.formats,
      vec![TransferFormat::Jpeg, TransferFormat::Raw]
    );
    assert_eq!(
      capabilities.jpeg_quality,
      Some(ValueRange {
        minimum: 1,
        maximum: 100
      })
    );
    assert_eq!(
      capabilities.resolutions,
      Some(Resolutions::List(vec![200, 300, 1200]))
    );
    assert_eq!(capabilities.color_modes, vec!["M001", "M008", "C024"]);
  }

  #[test]
  fn a_resolution_range_accepts_values_inside_it() {
    let capabilities = Capabilities::from_tokens(&[], &parse_tokens(b"#RSMRANGi0000050i0000600"));

    let resolutions = capabilities
      .resolutions
      .unwrap_or(Resolutions::List(Vec::new()));
    assert!(resolutions.accepts(300));
    assert!(!resolutions.accepts(1200));
  }

  #[test]
  fn sizes_convert_to_pixels_at_a_resolution() {
    assert_eq!(
      Size {
        width: 850,
        height: 7200
      }
      .in_pixels(300),
      Size {
        width: 2550,
        height: 21_600
      }
    );
  }
}
