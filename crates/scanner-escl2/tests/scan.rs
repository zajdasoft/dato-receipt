mod support;

use std::time::Duration;

use scanner_escl2::fake::FakeScanner;
use scanner_escl2::{
  BusyRetry, ScanError, ScanSettings, Scanner, SessionError, crop_to_paper, decode_page,
};
use support::{BACKGROUND, Paper, millimetres, pixels, scanned_page};

const RESOLUTION: u32 = 200;
const MAXIMUM_WIDTH: u32 = 850;
const MAXIMUM_HEIGHT: u32 = 7200;
/// The DS-80W's standard area height, 355.6 mm.
const STANDARD_HEIGHT: u32 = 1400;
/// The scanner's JPEG is cut to 8×8 blocks; edges may blur by one block.
const EDGE_TOLERANCE: u32 = 8;

fn settings() -> ScanSettings {
  ScanSettings {
    resolution: RESOLUTION,
    jpeg_quality: 85,
    ..ScanSettings::default()
  }
}

fn assert_close(actual: u32, expected: u32, what: &str) {
  assert!(
    actual.abs_diff(expected) <= EDGE_TOLERANCE,
    "{what}: {actual} is not within {EDGE_TOLERANCE} px of {expected}"
  );
}

#[test]
fn waits_for_paper_when_the_status_comes_in_the_data_block() {
  // The ES-50 over USB reports `#ERRADF PE ` in the STAT data block; reading
  // only the reply block took an empty feeder for a ready one and started the
  // scan before the receipt was in, which then jammed.
  let paper = Paper::Straight {
    width: millimetres(80.0, RESOLUTION),
    height: 600,
  };
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let page = scanned_page(
    image_width,
    640,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &paper,
    600,
  );
  let fake = FakeScanner::ds80w()
    .with_status_in_data()
    .with_empty_polls(2)
    .with_page(page);
  let mut scanner = Scanner::open(fake).expect("scanner opens");
  let mut pauses = 0;

  scanner
    .wait_for_paper(Duration::from_millis(500), &mut |_| pauses += 1)
    .expect("paper arrives");

  assert_eq!(pauses, 2);
  let fake = scanner.close().expect("session closes");
  assert_eq!(fake.status_polls(), 3);
}

#[test]
fn waits_with_no_paper_and_starts_once_paper_is_in() {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let paper = Paper::Straight {
    width: millimetres(80.0, RESOLUTION),
    height: 600,
  };
  let page = scanned_page(
    image_width,
    640,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &paper,
    600,
  );
  let fake = FakeScanner::ds80w().with_empty_polls(3).with_page(page);
  let mut scanner = Scanner::open(fake).expect("scanner opens");
  let mut pauses = Vec::new();

  scanner
    .wait_for_paper(Duration::from_millis(500), &mut |duration| {
      pauses.push(duration)
    })
    .expect("paper arrives");
  let capabilities = scanner.capabilities().expect("capabilities are read");
  let scanned = scanner
    .scan(&capabilities, &settings())
    .expect("page is scanned");

  assert_eq!(pauses, vec![Duration::from_millis(500); 3]);
  assert_eq!((scanned.width, scanned.height), (image_width, 600));
  let fake = scanner.close().expect("session closes");
  assert_eq!(fake.status_polls(), 4);
}

#[test]
fn requests_the_maximum_length_in_jpeg_at_the_chosen_quality() {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let page = scanned_page(
    image_width,
    64,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &Paper::Straight {
      width: 600,
      height: 64,
    },
    64,
  );
  let mut scanner = Scanner::open(FakeScanner::ds80w().with_page(page)).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  scanner
    .scan(&capabilities, &settings())
    .expect("page is scanned");

  let fake = scanner.close().expect("session closes");
  let parameters =
    String::from_utf8(fake.parameters().expect("parameters were sent").to_vec()).expect("text");
  assert!(parameters.starts_with("#ADF"), "{parameters}");
  assert!(parameters.contains("#FMTJPG "), "{parameters}");
  assert!(parameters.contains("#JPGd085"), "{parameters}");
  assert!(parameters.contains("#RSMd200#RSSd200"), "{parameters}");
  assert!(
    parameters.contains("#ACQi0000000i0000000i0001700i0014400"),
    "{parameters}"
  );
}

#[test]
fn a_receipt_is_cut_to_the_page_end_and_cropped_from_the_background() {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let receipt_width = millimetres(80.0, RESOLUTION);
  let receipt_height = millimetres(330.0, RESOLUTION);
  let paper = Paper::Straight {
    width: receipt_width,
    height: receipt_height,
  };
  let page = scanned_page(
    image_width,
    receipt_height + 80,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &paper,
    receipt_height + 40,
  );
  let mut scanner = Scanner::open(FakeScanner::ds80w().with_page(page)).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let scanned = scanner
    .scan(&capabilities, &settings())
    .expect("page is scanned");
  let cut = decode_page(&scanned).expect("page decodes");
  let receipt = crop_to_paper(&cut);

  assert_eq!(
    (cut.width(), cut.height()),
    (image_width, receipt_height + 40)
  );
  assert_close(receipt.width(), receipt_width, "receipt width");
  assert_close(receipt.height(), receipt_height, "receipt height");
  let right_column_mean = (0..receipt.height())
    .map(|y| u32::from(receipt.pixel(receipt.width() - 1, y)))
    .sum::<u32>()
    / receipt.height();
  let bottom_row_mean = (0..receipt.width())
    .map(|x| u32::from(receipt.pixel(x, receipt.height() - 1)))
    .sum::<u32>()
    / receipt.width();
  assert!(
    right_column_mean > u32::from(BACKGROUND) * 4,
    "dark background left on the right: {right_column_mean}"
  );
  assert!(
    bottom_row_mean > u32::from(BACKGROUND) * 4,
    "dark band left at the bottom: {bottom_row_mean}"
  );
}

#[test]
fn a_strip_longer_than_the_standard_area_scans_complete() {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let strip_height = millimetres(600.0, RESOLUTION);
  assert!(strip_height > pixels(STANDARD_HEIGHT, RESOLUTION));
  let paper = Paper::Straight {
    width: millimetres(80.0, RESOLUTION),
    height: strip_height,
  };
  let page = scanned_page(
    image_width,
    strip_height,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &paper,
    strip_height,
  );
  let mut scanner = Scanner::open(FakeScanner::ds80w().with_page(page).with_chunk_size(65_536))
    .expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let scanned = scanner
    .scan(&capabilities, &settings())
    .expect("page is scanned");
  let receipt = crop_to_paper(&decode_page(&scanned).expect("page decodes"));

  assert_close(receipt.height(), strip_height, "strip height");
}

#[test]
fn an_a4_sheet_comes_back_at_a4_height() {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let a4_width = millimetres(210.0, RESOLUTION);
  let a4_height = millimetres(297.0, RESOLUTION);
  let paper = Paper::Straight {
    width: a4_width,
    height: a4_height,
  };
  let page = scanned_page(
    image_width,
    a4_height + 8,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &paper,
    a4_height,
  );
  let mut scanner = Scanner::open(FakeScanner::ds80w().with_page(page)).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let scanned = scanner
    .scan(&capabilities, &settings())
    .expect("page is scanned");
  let cut = decode_page(&scanned).expect("page decodes");
  let sheet = crop_to_paper(&cut);

  assert_eq!(cut.height(), a4_height);
  assert_close(sheet.height(), a4_height, "A4 height");
  assert_close(sheet.width(), a4_width, "A4 width");
}

#[test]
fn a_crooked_insert_keeps_the_whole_paper() {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let width = millimetres(80.0, RESOLUTION);
  let height = millimetres(200.0, RESOLUTION);
  let degrees: f64 = 6.0;
  let left = f64::from(height) * degrees.to_radians().sin() + 4.0;
  let paper = Paper::Crooked {
    width,
    height,
    degrees,
    left,
  };
  let radians = degrees.to_radians();
  let bounding_width =
    (f64::from(width) * radians.cos() + f64::from(height) * radians.sin()).ceil() as u32;
  let bounding_height =
    (f64::from(width) * radians.sin() + f64::from(height) * radians.cos()).ceil() as u32;
  let page = scanned_page(
    image_width,
    bounding_height + 60,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &paper,
    bounding_height + 30,
  );
  let mut scanner = Scanner::open(FakeScanner::ds80w().with_page(page)).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let scanned = scanner
    .scan(&capabilities, &settings())
    .expect("page is scanned");
  let receipt = crop_to_paper(&decode_page(&scanned).expect("page decodes"));

  assert!(
    receipt.width() + EDGE_TOLERANCE >= bounding_width,
    "{} < {bounding_width}",
    receipt.width()
  );
  assert!(
    receipt.height() + EDGE_TOLERANCE >= bounding_height,
    "{} < {bounding_height}",
    receipt.height()
  );
  assert_close(receipt.width(), bounding_width, "crooked width");
  assert_close(receipt.height(), bounding_height, "crooked height");
}

#[test]
fn a_paper_jam_is_reported() {
  let mut scanner =
    Scanner::open(FakeScanner::ds80w().with_scan_error("ADF PJ ")).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let result = scanner.scan(&capabilities, &settings());

  assert!(
    matches!(result, Err(SessionError::Scan(ScanError::PaperJam))),
    "{result:?}"
  );
}

#[test]
fn a_quality_outside_the_scanner_range_is_refused_before_scanning() {
  let mut scanner = Scanner::open(FakeScanner::ds80w()).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let result = scanner.scan(
    &capabilities,
    &ScanSettings {
      jpeg_quality: 101,
      ..settings()
    },
  );

  assert!(
    matches!(result, Err(SessionError::Unsupported(_))),
    "{result:?}"
  );
  let fake = scanner.close().expect("session closes");
  assert!(fake.parameters().is_none());
}

fn no_wait(attempts: u32) -> BusyRetry {
  BusyRetry {
    attempts,
    interval: Duration::ZERO,
  }
}

#[test]
fn a_scan_the_scanner_is_briefly_busy_for_is_sent_again() {
  let paper = Paper::Straight {
    width: millimetres(80.0, RESOLUTION),
    height: 300,
  };
  let page = scanned_page(pixels(MAXIMUM_WIDTH, RESOLUTION), 320, 320, &paper, 300);
  let fake = FakeScanner::ds80w()
    .with_busy("PARA", 2)
    .with_busy("TRDT", 1)
    .with_page(page);
  let mut scanner = Scanner::open(fake)
    .expect("scanner opens")
    .with_busy_retry(no_wait(3));
  let capabilities = scanner.capabilities().expect("capabilities are read");

  let scanned = scanner.scan(&capabilities, &settings());

  assert!(scanned.is_ok(), "{:?}", scanned.err());
}

#[test]
fn waiting_asks_again_while_the_scanner_pulls_the_paper_in() {
  let page = scanned_page(
    pixels(MAXIMUM_WIDTH, RESOLUTION),
    100,
    100,
    &Paper::Straight {
      width: 100,
      height: 100,
    },
    100,
  );
  let fake = FakeScanner::ds80w()
    .with_empty_polls(2)
    .with_busy("STAT", 3)
    .with_page(page);
  let mut scanner = Scanner::open(fake).expect("scanner opens");
  let mut pauses = 0;

  let waited = scanner.wait_for_paper(Duration::ZERO, &mut |_| pauses += 1);

  assert!(waited.is_ok(), "{waited:?}");
  assert_eq!(pauses, 5);
}

#[test]
fn a_scanner_that_stays_busy_is_reported_busy() {
  let fake = FakeScanner::ds80w().with_busy("INFO", 10);
  let mut scanner = Scanner::open(fake)
    .expect("scanner opens")
    .with_busy_retry(no_wait(2));

  let result = scanner.capabilities();

  assert!(
    matches!(result, Err(SessionError::Busy)),
    "{:?}",
    result.err()
  );
}

/// What a BUSY reply might carry in a data block (#28): whether the ES-50
/// or the DS-80W ever announce one is not recorded yet.
const BUSY_DATA: &[u8] = b"#nrdBUSY#---";

#[test]
fn a_busy_status_carrying_data_is_drained_and_the_wait_goes_on() {
  let page = scanned_page(
    pixels(MAXIMUM_WIDTH, RESOLUTION),
    100,
    100,
    &Paper::Straight {
      width: 100,
      height: 100,
    },
    100,
  );
  let fake = FakeScanner::ds80w()
    .with_empty_polls(1)
    .with_busy("STAT", 2)
    .with_busy_data(BUSY_DATA)
    .with_page(page);
  let mut scanner = Scanner::open(fake)
    .expect("scanner opens")
    .with_busy_retry(no_wait(3));
  let capabilities = scanner.capabilities().expect("capabilities are read");
  let mut pauses = 0;

  let waited = scanner.wait_for_paper(Duration::ZERO, &mut |_| pauses += 1);
  let scanned = scanner.scan(&capabilities, &settings());

  assert!(waited.is_ok(), "{waited:?}");
  assert_eq!(pauses, 3, "one empty poll, two busy ones");
  assert!(scanned.is_ok(), "{:?}", scanned.err());
}

#[test]
fn a_busy_reply_carrying_data_is_drained_before_it_is_sent_again() {
  let fake = FakeScanner::ds80w()
    .with_busy("INFO", 2)
    .with_busy_data(BUSY_DATA);
  let mut scanner = Scanner::open(fake)
    .expect("scanner opens")
    .with_busy_retry(no_wait(3));

  let capabilities = scanner.capabilities();

  assert_eq!(
    capabilities
      .ok()
      .and_then(|capabilities| capabilities.product),
    Some("DS-80W".to_string()),
    "the reply after the busy ones reads cleanly"
  );
}
