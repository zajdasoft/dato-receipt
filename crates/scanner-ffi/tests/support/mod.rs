#![allow(dead_code)]

use scanner_escl2::fake::{FakePage, declare_jpeg_height};

pub const BACKGROUND: u8 = 25;
pub const PAPER: u8 = 235;
pub const INK: u8 = 20;
pub const RESOLUTION: u32 = 300;
/// The DS-80W's maximum feeder length, in hundredths of an inch.
pub const MAXIMUM_HEIGHT: u32 = 7200;
pub const MAXIMUM_WIDTH: u32 = 850;

/// What the DS-80W sends for a receipt `paper_width` × `paper_height` pixels
/// at the left edge, on its dark background, at 300 dpi: a JPEG as wide as
/// the feeder whose header declares the maximum length.
pub fn receipt_page(paper_width: u32, paper_height: u32) -> FakePage {
  let image_width = MAXIMUM_WIDTH * RESOLUTION / 100;
  let transferred_height = paper_height + 40;
  let mut pixels = Vec::with_capacity((image_width * transferred_height) as usize);
  for y in 0..transferred_height {
    for x in 0..image_width {
      let inside = x < paper_width && y < paper_height;
      let text_line = y % 40 < 6 && x % 50 > 8 && x % 50 < 40;
      pixels.push(match (inside, text_line) {
        (true, true) => INK,
        (true, false) => PAPER,
        (false, _) => BACKGROUND,
      });
    }
  }
  let mut jpeg = Vec::new();
  jpeg_encoder::Encoder::new(&mut jpeg, 90)
    .encode(
      &pixels,
      u16::try_from(image_width).expect("test width fits u16"),
      u16::try_from(transferred_height).expect("test height fits u16"),
      jpeg_encoder::ColorType::Luma,
    )
    .expect("test JPEG encodes");
  let jpeg = declare_jpeg_height(&jpeg, MAXIMUM_HEIGHT * RESOLUTION / 100)
    .expect("test JPEG has a frame header");
  FakePage {
    jpeg,
    width: image_width,
    height: transferred_height,
  }
}

/// `text` in the lowercase hexadecimal the recording uses.
pub fn hex(text: &[u8]) -> String {
  text.iter().map(|byte| format!("{byte:02x}")).collect()
}
