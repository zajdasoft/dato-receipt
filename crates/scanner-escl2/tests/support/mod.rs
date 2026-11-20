#![allow(dead_code)]

use scanner_escl2::fake::{FakePage, declare_jpeg_height};

pub const BACKGROUND: u8 = 25;
pub const PAPER: u8 = 235;
pub const INK: u8 = 20;

/// A paper outline on the scanner's dark background, in pixels.
pub enum Paper {
  /// An axis-aligned sheet at the left edge (the feeder aligns paper left).
  Straight { width: u32, height: u32 },
  /// A sheet rotated by `degrees` around its top-left corner, shifted right
  /// by `left` pixels so it stays inside the image.
  Crooked {
    width: u32,
    height: u32,
    degrees: f64,
    left: f64,
  },
}

impl Paper {
  fn contains(&self, x: f64, y: f64) -> bool {
    match self {
      Paper::Straight { width, height } => x < f64::from(*width) && y < f64::from(*height),
      Paper::Crooked {
        width,
        height,
        degrees,
        left,
      } => {
        let radians = degrees.to_radians();
        let (sin, cos) = radians.sin_cos();
        let shifted = x - left;
        let along = shifted * cos + y * sin;
        let across = -shifted * sin + y * cos;
        along >= 0.0 && along < f64::from(*width) && across >= 0.0 && across < f64::from(*height)
      }
    }
  }
}

/// Renders what the scanner sends for one page: `image_width` pixels wide,
/// `transferred_height` rows of data (the paper plus the background the
/// scanner kept reading), with a JPEG header that declares the requested
/// `declared_height`, as the DS-80W does.
pub fn scanned_page(
  image_width: u32,
  transferred_height: u32,
  declared_height: u32,
  paper: &Paper,
  page_end_height: u32,
) -> FakePage {
  let mut pixels = Vec::with_capacity((image_width * transferred_height) as usize);
  for y in 0..transferred_height {
    for x in 0..image_width {
      let inside = paper.contains(f64::from(x) + 0.5, f64::from(y) + 0.5);
      let text_line = y % 40 < 6 && x % 50 > 8 && x % 50 < 40;
      let value = match (inside, text_line) {
        (true, true) => INK,
        (true, false) => PAPER,
        (false, _) => BACKGROUND,
      };
      pixels.push(value);
    }
  }
  let mut jpeg = Vec::new();
  let mut encoder = jpeg_encoder::Encoder::new(&mut jpeg, 90);
  encoder.set_restart_interval(8);
  encoder
    .encode(
      &pixels,
      u16::try_from(image_width).expect("test width fits u16"),
      u16::try_from(transferred_height).expect("test height fits u16"),
      jpeg_encoder::ColorType::Luma,
    )
    .expect("test JPEG encodes");
  let jpeg = declare_jpeg_height(&jpeg, declared_height).expect("test JPEG has a frame header");
  FakePage {
    jpeg,
    width: image_width,
    height: page_end_height,
  }
}

/// Pixels per hundredth of an inch at `resolution`.
pub fn pixels(hundredths_of_inch: u32, resolution: u32) -> u32 {
  hundredths_of_inch * resolution / 100
}

/// Millimetres to pixels at `resolution`.
pub fn millimetres(millimetres: f64, resolution: u32) -> u32 {
  (millimetres / 25.4 * f64::from(resolution)).round() as u32
}
