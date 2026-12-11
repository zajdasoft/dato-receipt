//! The USB transport drives the scan session with raw ESC/I-2 and no network
//! frame: a full scan over `UsbTransport` yields exactly what the same scanner
//! yields when driven directly, proving the session is transport-agnostic.
//!
//! The fake pipe is backed by the existing `FakeScanner`: a write delivers a
//! command and buffers the reply, a read returns buffered bytes (or, for a
//! data read with no preceding command, the announced data). No real scanner.

mod support;

use std::time::Duration;

use scanner_escl2::fake::{FakePage, FakeScanner};
use scanner_escl2::usb::{BulkPipe, UsbTransport};
use scanner_escl2::{
  ScanSettings, Scanner, Transport, TransportError, crop_to_paper, decode_page,
};
use support::{Paper, millimetres, pixels, scanned_page};

const RESOLUTION: u32 = 200;
const MAXIMUM_WIDTH: u32 = 850;
const MAXIMUM_HEIGHT: u32 = 7200;

/// A fake bulk interface backed by a `FakeScanner`, speaking raw ESC/I-2.
struct FakeBulkScanner {
  scanner: FakeScanner,
  pending: Option<Vec<u8>>,
}

impl FakeBulkScanner {
  fn new(scanner: FakeScanner) -> Self {
    FakeBulkScanner {
      scanner,
      pending: None,
    }
  }
}

impl BulkPipe for FakeBulkScanner {
  fn write_bulk(&mut self, data: &[u8]) -> Result<(), TransportError> {
    self.pending = Some(self.scanner.exchange(data, 0)?);
    Ok(())
  }

  fn read_bulk(&mut self, maximum: usize) -> Result<Vec<u8>, TransportError> {
    let mut reply = match self.pending.take() {
      Some(reply) => reply,
      None => self.scanner.exchange(&[], 0)?,
    };
    reply.truncate(maximum);
    Ok(reply)
  }
}

fn settings() -> ScanSettings {
  ScanSettings {
    resolution: RESOLUTION,
    jpeg_quality: 85,
    ..ScanSettings::default()
  }
}

fn receipt_page() -> FakePage {
  let image_width = pixels(MAXIMUM_WIDTH, RESOLUTION);
  let receipt_height = millimetres(200.0, RESOLUTION);
  scanned_page(
    image_width,
    receipt_height + 40,
    pixels(MAXIMUM_HEIGHT, RESOLUTION),
    &Paper::Straight {
      width: millimetres(80.0, RESOLUTION),
      height: receipt_height,
    },
    receipt_height + 20,
  )
}

fn scan_directly(page: FakePage) -> (u32, u32, Vec<u8>) {
  let mut scanner = Scanner::open(FakeScanner::ds80w().with_page(page)).expect("scanner opens");
  let capabilities = scanner.capabilities().expect("capabilities");
  let scanned = scanner.scan(&capabilities, &settings()).expect("scan");
  scanner.close().expect("close");
  let receipt = crop_to_paper(&decode_page(&scanned).expect("decode"));
  (receipt.width(), receipt.height(), receipt.pixels().to_vec())
}

#[test]
fn a_full_scan_over_usb_matches_a_direct_scan() {
  let reference = scan_directly(receipt_page());

  let pipe = FakeBulkScanner::new(
    FakeScanner::ds80w()
      .with_empty_polls(2)
      .with_page(receipt_page())
      .with_chunk_size(4096),
  );
  let mut scanner = Scanner::open(UsbTransport::new(pipe)).expect("usb scanner opens");
  scanner
    .wait_for_paper(Duration::from_millis(1), &mut |_| {})
    .expect("paper arrives");
  let capabilities = scanner.capabilities().expect("capabilities over usb");
  let scanned = scanner
    .scan(&capabilities, &settings())
    .expect("scan over usb");
  scanner.close().expect("session closes");
  let receipt = crop_to_paper(&decode_page(&scanned).expect("decode"));

  assert_eq!(
    (receipt.width(), receipt.height(), receipt.pixels().to_vec()),
    reference,
    "the USB scan differs from the direct scan"
  );
}

#[test]
fn capabilities_are_read_over_usb() {
  let pipe = FakeBulkScanner::new(FakeScanner::ds80w());
  let mut scanner = Scanner::open(UsbTransport::new(pipe)).expect("usb scanner opens");

  let capabilities = scanner.capabilities().expect("capabilities over usb");

  assert_eq!(capabilities.product.as_deref(), Some("DS-80W"));
}
