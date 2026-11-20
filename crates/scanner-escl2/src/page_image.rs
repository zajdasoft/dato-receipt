//! From the scanner's JPEG to the receipt: decode tolerantly (the stream
//! ends at the paper end although the header declares the requested
//! height), cut to the page size from `pen`, crop the paper from the dark
//! scanner background.

use thiserror::Error;
use zune_jpeg::JpegDecoder;
use zune_jpeg::zune_core::colorspace::ColorSpace;
use zune_jpeg::zune_core::options::DecoderOptions;

use crate::session::ScannedPage;

/// The largest dimension a JPEG header can declare.
const JPEG_DIMENSION_LIMIT: usize = 65_535;
/// Below this gap between the mean of the dark and the bright pixels there
/// is no paper edge to crop to.
const MINIMUM_CONTRAST: f64 = 48.0;
/// A bright region smaller than the largest one by this factor is noise.
const NOISE_RATIO: usize = 50;

/// Problems turning a scanned page into an image.
#[derive(Debug, Error, PartialEq, Eq)]
pub enum ImageError {
  #[error("the page could not be decoded: {0}")]
  Decode(String),
  #[error("the scanner reported an empty page ({width} × {height})")]
  EmptyPage { width: u32, height: u32 },
}

/// An 8-bit gray image, row by row.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GrayImage {
  width: u32,
  height: u32,
  pixels: Vec<u8>,
}

impl GrayImage {
  /// An image of `width` × `height` pixels, or `None` if `pixels` does not
  /// have that many.
  pub fn new(width: u32, height: u32, pixels: Vec<u8>) -> Option<GrayImage> {
    (pixels.len() == width as usize * height as usize).then_some(GrayImage {
      width,
      height,
      pixels,
    })
  }

  pub fn width(&self) -> u32 {
    self.width
  }

  pub fn height(&self) -> u32 {
    self.height
  }

  /// The pixels row by row.
  pub fn pixels(&self) -> &[u8] {
    &self.pixels
  }

  /// The pixel at column `x`, row `y`; 0 outside the image.
  pub fn pixel(&self, x: u32, y: u32) -> u8 {
    if x >= self.width || y >= self.height {
      return 0;
    }
    self.pixels[y as usize * self.width as usize + x as usize]
  }

  /// The part of the image from (`left`, `top`) of `width` × `height`,
  /// clamped to the image.
  pub fn region(&self, left: u32, top: u32, width: u32, height: u32) -> GrayImage {
    let left = left.min(self.width);
    let top = top.min(self.height);
    let width = width.min(self.width - left);
    let height = height.min(self.height - top);
    let mut pixels = Vec::with_capacity(width as usize * height as usize);
    for row in top..top + height {
      let start = row as usize * self.width as usize + left as usize;
      pixels.extend_from_slice(&self.pixels[start..start + width as usize]);
    }
    GrayImage {
      width,
      height,
      pixels,
    }
  }
}

/// Decodes the page's JPEG to gray and cuts it to the size the scanner
/// reported at page end.
pub fn decode_page(page: &ScannedPage) -> Result<GrayImage, ImageError> {
  if page.width == 0 || page.height == 0 {
    return Err(ImageError::EmptyPage {
      width: page.width,
      height: page.height,
    });
  }
  let options = DecoderOptions::default()
    .jpeg_set_out_colorspace(ColorSpace::Luma)
    .set_max_width(JPEG_DIMENSION_LIMIT)
    .set_max_height(JPEG_DIMENSION_LIMIT);
  let mut decoder = JpegDecoder::new_with_options(std::io::Cursor::new(&page.jpeg), options);
  let pixels = decoder
    .decode()
    .map_err(|error| ImageError::Decode(error.to_string()))?;
  let (width, height) = decoder
    .dimensions()
    .ok_or_else(|| ImageError::Decode("no dimensions".to_string()))?;
  let width = u32::try_from(width).map_err(|_| ImageError::Decode(format!("width {width}")))?;
  let height = u32::try_from(height).map_err(|_| ImageError::Decode(format!("height {height}")))?;
  let image = GrayImage::new(width, height, pixels)
    .ok_or_else(|| ImageError::Decode("decoded size does not match the header".to_string()))?;
  Ok(image.region(0, 0, page.width, page.height))
}

/// Crops the image to the paper: separates bright paper from the dark
/// background by Otsu's threshold, drops bright specks, and keeps the
/// bounding box of what is left. A crooked sheet keeps its corners; an
/// image without a clear paper edge comes back unchanged.
pub fn crop_to_paper(image: &GrayImage) -> GrayImage {
  let Some(threshold) = paper_threshold(image.pixels()) else {
    return image.clone();
  };
  match paper_bounds(image, threshold) {
    Some(bounds) => image.region(
      bounds.left,
      bounds.top,
      bounds.right - bounds.left + 1,
      bounds.bottom - bounds.top + 1,
    ),
    None => image.clone(),
  }
}

fn paper_threshold(pixels: &[u8]) -> Option<u8> {
  let mut histogram = [0u64; 256];
  for &value in pixels {
    histogram[usize::from(value)] += 1;
  }
  let total = pixels.len() as f64;
  let total_sum: f64 = histogram
    .iter()
    .enumerate()
    .map(|(value, &count)| value as f64 * count as f64)
    .sum();
  let mut best: Option<(f64, u8, f64)> = None;
  let mut dark_count = 0.0;
  let mut dark_sum = 0.0;
  for (value, &count) in histogram.iter().enumerate().take(255) {
    dark_count += count as f64;
    dark_sum += value as f64 * count as f64;
    let bright_count = total - dark_count;
    if dark_count == 0.0 || bright_count == 0.0 {
      continue;
    }
    let dark_mean = dark_sum / dark_count;
    let bright_mean = (total_sum - dark_sum) / bright_count;
    let separation = dark_count * bright_count * (bright_mean - dark_mean).powi(2);
    if best.is_none_or(|(best_separation, _, _)| separation > best_separation) {
      best = Some((separation, value as u8, bright_mean - dark_mean));
    }
  }
  let (_, threshold, contrast) = best?;
  (contrast >= MINIMUM_CONTRAST).then_some(threshold)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct Bounds {
  left: u32,
  top: u32,
  right: u32,
  bottom: u32,
  area: usize,
}

impl Bounds {
  fn union(self, other: Bounds) -> Bounds {
    Bounds {
      left: self.left.min(other.left),
      top: self.top.min(other.top),
      right: self.right.max(other.right),
      bottom: self.bottom.max(other.bottom),
      area: self.area + other.area,
    }
  }
}

fn paper_bounds(image: &GrayImage, threshold: u8) -> Option<Bounds> {
  let regions = bright_regions(image, threshold);
  let largest = regions.iter().map(|region| region.area).max()?;
  regions
    .into_iter()
    .filter(|region| region.area * NOISE_RATIO >= largest)
    .reduce(Bounds::union)
}

fn bright_regions(image: &GrayImage, threshold: u8) -> Vec<Bounds> {
  let width = image.width() as usize;
  let height = image.height() as usize;
  let pixels = image.pixels();
  let mut visited = vec![false; pixels.len()];
  let mut regions = Vec::new();
  let mut stack = Vec::new();
  for start in 0..pixels.len() {
    if visited[start] || pixels[start] <= threshold {
      continue;
    }
    visited[start] = true;
    stack.push(start);
    let mut bounds = Bounds {
      left: u32::MAX,
      top: u32::MAX,
      right: 0,
      bottom: 0,
      area: 0,
    };
    while let Some(index) = stack.pop() {
      let (x, y) = (index % width, index / width);
      bounds.left = bounds.left.min(x as u32);
      bounds.right = bounds.right.max(x as u32);
      bounds.top = bounds.top.min(y as u32);
      bounds.bottom = bounds.bottom.max(y as u32);
      bounds.area += 1;
      let neighbours = [
        (x > 0).then(|| index - 1),
        (x + 1 < width).then(|| index + 1),
        (y > 0).then(|| index - width),
        (y + 1 < height).then(|| index + width),
      ];
      for neighbour in neighbours.into_iter().flatten() {
        if !visited[neighbour] && pixels[neighbour] > threshold {
          visited[neighbour] = true;
          stack.push(neighbour);
        }
      }
    }
    regions.push(bounds);
  }
  regions
}

#[cfg(test)]
mod tests {
  use super::*;

  const DARK: u8 = 20;
  const WHITE: u8 = 230;

  fn image(width: u32, height: u32, paint: impl Fn(u32, u32) -> u8) -> GrayImage {
    let pixels = (0..height)
      .flat_map(|y| (0..width).map(move |x| (x, y)))
      .map(|(x, y)| paint(x, y))
      .collect();
    GrayImage::new(width, height, pixels).unwrap_or_else(|| GrayImage {
      width: 0,
      height: 0,
      pixels: Vec::new(),
    })
  }

  fn jpeg(width: u16, height: u16, value: u8) -> Vec<u8> {
    let mut bytes = Vec::new();
    let pixels = vec![value; usize::from(width) * usize::from(height)];
    let result = jpeg_encoder::Encoder::new(&mut bytes, 90).encode(
      &pixels,
      width,
      height,
      jpeg_encoder::ColorType::Luma,
    );
    assert!(result.is_ok());
    bytes
  }

  #[test]
  fn a_page_is_cut_to_the_page_end_size() {
    let page = ScannedPage {
      jpeg: jpeg(64, 48, WHITE),
      width: 40,
      height: 30,
      resolution: 300,
    };

    let cut = decode_page(&page);

    assert_eq!(
      cut.map(|image| (image.width(), image.height())),
      Ok((40, 30))
    );
  }

  #[test]
  fn a_header_declaring_the_full_long_paper_height_decodes() {
    let declared =
      crate::fake::declare_jpeg_height(&jpeg(32, 16, WHITE), 21_600).unwrap_or_default();
    let page = ScannedPage {
      jpeg: declared,
      width: 32,
      height: 16,
      resolution: 300,
    };

    let cut = decode_page(&page);

    assert_eq!(
      cut.map(|image| (image.width(), image.height(), image.pixel(5, 5) > 200)),
      Ok((32, 16, true))
    );
  }

  #[test]
  fn an_empty_page_end_is_refused() {
    let page = ScannedPage {
      jpeg: jpeg(8, 8, WHITE),
      width: 0,
      height: 8,
      resolution: 300,
    };

    assert_eq!(
      decode_page(&page),
      Err(ImageError::EmptyPage {
        width: 0,
        height: 8
      })
    );
  }

  #[test]
  fn paper_is_cropped_from_the_dark_background() {
    let scan = image(100, 80, |x, y| if x < 40 && y < 60 { WHITE } else { DARK });

    let paper = crop_to_paper(&scan);

    assert_eq!((paper.width(), paper.height()), (40, 60));
  }

  #[test]
  fn printed_text_does_not_split_the_paper() {
    let scan = image(100, 80, |x, y| {
      match (x < 40 && y < 60, y % 10 < 3 && (5..35).contains(&x)) {
        (true, true) => DARK,
        (true, false) => WHITE,
        (false, _) => DARK,
      }
    });

    let paper = crop_to_paper(&scan);

    assert_eq!((paper.width(), paper.height()), (40, 60));
  }

  #[test]
  fn a_bright_speck_on_the_background_is_ignored() {
    let scan = image(100, 80, |x, y| {
      if (x < 40 && y < 60) || (x == 90 && y == 75) {
        WHITE
      } else {
        DARK
      }
    });

    let paper = crop_to_paper(&scan);

    assert_eq!((paper.width(), paper.height()), (40, 60));
  }

  #[test]
  fn an_image_without_contrast_is_left_alone() {
    let scan = image(30, 20, |x, _| if x < 10 { 120 } else { 130 });

    assert_eq!(crop_to_paper(&scan), scan);
  }
}
