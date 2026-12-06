//! The bridge the phone drives (#14): one session against the fake DS-80W,
//! reachability, and the diagnostic recording.

mod support;

use std::net::TcpListener;
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

use scanner_escl2::fake::FakeScanner;
use scanner_escl2::{ScannedPage, decode_page};
use scanner_ffi::{ScanSession, ScannerProblem, scanner_address, scanner_is_reachable};
use support::{RESOLUTION, hex, receipt_page};

const POLL: Duration = Duration::from_millis(5);
const EDGE_TOLERANCE: u32 = 8;

fn open(fake: FakeScanner) -> Arc<ScanSession> {
  ScanSession::over(Box::new(fake), POLL).expect("the fake scanner opens")
}

#[test]
fn a_receipt_comes_back_cut_to_the_paper_as_a_gray_jpeg() {
  let session = open(
    FakeScanner::ds80w()
      .with_empty_polls(2)
      .with_page(receipt_page(945, 3900)),
  );

  session.wait_for_paper().expect("paper arrives");
  let receipt = session.scan().expect("the receipt is scanned");
  session.finish();

  assert_eq!(receipt.resolution, RESOLUTION);
  assert!(
    receipt.width.abs_diff(945) <= EDGE_TOLERANCE,
    "width {}",
    receipt.width
  );
  assert!(
    receipt.height.abs_diff(3900) <= EDGE_TOLERANCE,
    "height {}",
    receipt.height
  );
  let decoded = decode_page(&ScannedPage {
    jpeg: receipt.jpeg.clone(),
    width: receipt.width,
    height: receipt.height,
    resolution: receipt.resolution,
  })
  .expect("the bridge returns a readable JPEG");
  assert_eq!(
    (decoded.width(), decoded.height()),
    (receipt.width, receipt.height)
  );
}

#[test]
fn the_session_reads_the_scanner_model() {
  let session = open(FakeScanner::ds80w());

  assert_eq!(session.product().as_deref(), Some("DS-80W"));
}

#[test]
fn cancelling_stops_the_wait_for_paper_and_finishing_tells_the_scanner() {
  let session = open(FakeScanner::ds80w());
  let canceller = Arc::clone(&session);
  let started = Instant::now();

  let cancel = thread::spawn(move || {
    thread::sleep(Duration::from_millis(50));
    canceller.cancel();
  });
  let result = session.wait_for_paper();
  cancel.join().expect("the cancelling thread ends");
  session.finish();

  assert!(
    matches!(result, Err(ScannerProblem::Cancelled)),
    "{result:?}"
  );
  assert!(started.elapsed() < Duration::from_secs(2));
  assert!(session.recording().contains(&hex(b"FIN x0000000")));
}

#[test]
fn a_paper_jam_is_reported_as_such_and_the_session_is_recorded() {
  let session = open(FakeScanner::ds80w().with_scan_error("ADF PJ "));

  session
    .wait_for_paper()
    .expect("the jammed paper is in the feeder");
  let result = session.scan();

  assert!(
    matches!(result, Err(ScannerProblem::PaperJam)),
    "{result:?}"
  );
  let recording = session.recording();
  assert!(recording.contains(&hex(b"INFOx0000000")), "{recording}");
  assert!(recording.contains(&hex(b"#errADF PJ ")), "{recording}");
}

#[test]
fn the_recording_keeps_the_protocol_and_leaves_out_the_image() {
  let page = receipt_page(945, 600);
  let image_start = hex(&page.jpeg[..64]);
  let session = open(FakeScanner::ds80w().with_page(page));

  session.wait_for_paper().expect("paper arrives");
  session.scan().expect("the receipt is scanned");
  session.finish();
  let recording = session.recording();

  assert!(recording.contains(&hex(b"PARAx")), "{recording}");
  assert!(recording.contains(&hex(b"IMG x0000000")), "{recording}");
  assert!(recording.contains("image bytes left out"), "{recording}");
  assert!(
    !recording.contains(&image_start),
    "the image bytes are in the recording"
  );
}

#[test]
fn an_address_without_a_listener_is_not_reachable() {
  let listener = TcpListener::bind("127.0.0.1:0").expect("a free port");
  let address = listener.local_addr().expect("its address").to_string();
  drop(listener);

  assert!(!scanner_is_reachable(address.clone(), 500));
  assert!(matches!(
    ScanSession::connect(address),
    Err(ScannerProblem::NotReachable { .. })
  ));
}

#[test]
fn an_address_with_a_listener_is_reachable() {
  let listener = TcpListener::bind("127.0.0.1:0").expect("a free port");
  let address = listener.local_addr().expect("its address").to_string();

  assert!(scanner_is_reachable(address, 500));
}

#[test]
fn the_scanner_port_is_added_when_the_address_has_none() {
  assert_eq!(scanner_address("192.168.223.1"), "192.168.223.1:1865");
  assert_eq!(scanner_address(" 192.168.223.1 "), "192.168.223.1:1865");
  assert_eq!(scanner_address("10.0.0.5:9000"), "10.0.0.5:9000");
  assert_eq!(scanner_address("scanner.local"), "scanner.local:1865");
}
