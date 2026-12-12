//! The bridge the phone drives (#14): one session against the fake DS-80W,
//! reachability, and the diagnostic recording.

mod support;

use std::net::TcpListener;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Condvar, Mutex, mpsc};
use std::thread;
use std::time::{Duration, Instant};

use scanner_escl2::fake::FakeScanner;
use scanner_escl2::{ScannedPage, Transport, TransportError, decode_page};
use scanner_ffi::{
  Connect, Connection, ScanSession, ScannerProblem, scanner_address, scanner_is_reachable,
};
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

/// A connection that breaks after `exchanges` exchanges, as the phone's did
/// after about two minutes of waiting: `Broken pipe (os error 32)`.
struct BreakingConnection {
  scanner: FakeScanner,
  exchanges: usize,
}

impl Transport for BreakingConnection {
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    if self.exchanges == 0 {
      return Err(TransportError::Io(std::io::Error::new(
        std::io::ErrorKind::BrokenPipe,
        "Broken pipe (os error 32)",
      )));
    }
    self.exchanges -= 1;
    self.scanner.exchange(request, reply_length)
  }
}

/// Lock (1), INFO and CAPA with their data (4), then three empty polls (6).
const EXCHANGES_BEFORE_THE_BREAK: usize = 11;

fn breaking_after_three_polls() -> Box<dyn Transport + Send> {
  Box::new(BreakingConnection {
    scanner: FakeScanner::ds80w(),
    exchanges: EXCHANGES_BEFORE_THE_BREAK,
  })
}

#[test]
fn a_connection_that_breaks_while_waiting_is_reopened_and_the_wait_goes_on() {
  let session = ScanSession::over_connections(
    vec![
      breaking_after_three_polls(),
      Box::new(
        FakeScanner::ds80w()
          .with_empty_polls(1)
          .with_page(receipt_page(945, 600)),
      ),
    ],
    POLL,
  )
  .expect("the first connection opens");

  session
    .wait_for_paper()
    .expect("paper arrives after reconnecting");
  let receipt = session.scan();
  session.finish();

  assert!(receipt.is_ok(), "{:?}", receipt.err());
  let recording = session.recording();
  assert!(
    recording.contains("connection lost (Broken pipe (os error 32)); reconnecting, attempt 1 of 4"),
    "{recording}"
  );
  assert_eq!(
    recording.matches(&hex(&[0x1C, b'X'])).count(),
    2,
    "locked twice"
  );
}

#[test]
fn a_connection_that_cannot_be_reopened_is_reported_after_the_attempts() {
  let session = ScanSession::over_connections(vec![breaking_after_three_polls()], POLL)
    .expect("the first connection opens");

  let result = session.wait_for_paper();

  assert!(
    matches!(result, Err(ScannerProblem::ConnectionLost { .. })),
    "{result:?}"
  );
  assert!(session.recording().contains("attempt 4 of 4"));
}

#[test]
fn a_scanner_busy_pulling_in_the_paper_is_asked_again() {
  let session = open(
    FakeScanner::ds80w()
      .with_empty_polls(2)
      .with_busy("STAT", 3)
      .with_page(receipt_page(945, 600)),
  );

  session
    .wait_for_paper()
    .expect("the paper is in once the scanner is no longer busy");
  let receipt = session.scan();

  assert!(receipt.is_ok(), "{:?}", receipt.err());
  assert!(session.recording().contains(&hex(b"#nrdBUSY")));
}

/// How long a read on the timed-out connection blocks before it fails: the
/// phone's reply timeout, shortened for the test.
const DEAD_READ: Duration = Duration::from_secs(2);

/// A connection lost by a timeout after `exchanges` exchanges: every later
/// write goes through, every read blocks for `dead_read` and then times out.
/// Counts the FIN sent to it.
struct TimedOutConnection {
  scanner: FakeScanner,
  exchanges: usize,
  finishes: Arc<AtomicUsize>,
  dead_read: Duration,
}

impl Transport for TimedOutConnection {
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    if self.exchanges == 0 {
      if request.starts_with(b"FIN ") {
        self.finishes.fetch_add(1, Ordering::SeqCst);
      }
      thread::sleep(self.dead_read);
      return Err(TransportError::Io(std::io::Error::new(
        std::io::ErrorKind::TimedOut,
        "Operation timed out (os error 60)",
      )));
    }
    self.exchanges -= 1;
    self.scanner.exchange(request, reply_length)
  }
}

fn timing_out_after_three_polls(finishes: &Arc<AtomicUsize>) -> Box<dyn Transport + Send> {
  Box::new(TimedOutConnection {
    scanner: FakeScanner::ds80w(),
    exchanges: EXCHANGES_BEFORE_THE_BREAK,
    finishes: Arc::clone(finishes),
    dead_read: DEAD_READ,
  })
}

fn timing_out(
  scanner: FakeScanner,
  exchanges: usize,
  finishes: &Arc<AtomicUsize>,
) -> Box<dyn Transport + Send> {
  Box::new(TimedOutConnection {
    scanner,
    exchanges,
    finishes: Arc::clone(finishes),
    dead_read: Duration::from_millis(20),
  })
}

#[test]
fn a_reconnect_after_a_timeout_does_not_wait_for_a_finish_to_the_dead_connection() {
  let finishes = Arc::new(AtomicUsize::new(0));
  let session = ScanSession::over_connections(
    vec![
      timing_out_after_three_polls(&finishes),
      Box::new(FakeScanner::ds80w().with_page(receipt_page(945, 600))),
    ],
    POLL,
  )
  .expect("the first connection opens");

  let started = Instant::now();
  session
    .wait_for_paper()
    .expect("paper arrives after reconnecting");
  let waited = started.elapsed();
  session.finish();

  assert_eq!(
    finishes.load(Ordering::SeqCst),
    0,
    "no FIN to the dead connection"
  );
  // One timed-out STAT read, then the reconnect without a second dead read.
  assert!(waited < DEAD_READ * 2, "waited {waited:?}");
}

#[test]
fn cancelling_while_reconnecting_after_a_timeout_returns_at_once() {
  let finishes = Arc::new(AtomicUsize::new(0));
  let session = ScanSession::over_connections(
    vec![timing_out_after_three_polls(&finishes)],
    Duration::from_millis(500),
  )
  .expect("the first connection opens");
  let waiting = Arc::clone(&session);
  let (sender, receiver) = mpsc::channel();

  thread::spawn(move || {
    let _ = sender.send(waiting.wait_for_paper());
  });
  let deadline = Instant::now() + Duration::from_secs(10);
  while !session.recording().contains("attempt 1 of 4") && Instant::now() < deadline {
    thread::sleep(Duration::from_millis(10));
  }
  let cancelled_at = Instant::now();
  session.cancel();
  let result = receiver
    .recv_timeout(Duration::from_secs(10))
    .expect("the wait returns");

  assert!(
    matches!(result, Err(ScannerProblem::Cancelled)),
    "{result:?}"
  );
  assert!(
    cancelled_at.elapsed() < Duration::from_secs(1),
    "returned {:?} after cancel",
    cancelled_at.elapsed()
  );
  assert_eq!(finishes.load(Ordering::SeqCst), 0);
}

/// Lock (1), INFO and CAPA with their data (4).
const EXCHANGES_TO_OPEN: usize = 5;

#[test]
fn a_connection_lost_during_the_scan_gets_no_finish() {
  let finishes = Arc::new(AtomicUsize::new(0));
  // Opened, one STAT that finds the paper in, then the connection is gone.
  let session = ScanSession::over(
    timing_out(
      FakeScanner::ds80w().with_page(receipt_page(945, 600)),
      EXCHANGES_TO_OPEN + 1,
      &finishes,
    ),
    POLL,
  )
  .expect("the connection opens");

  session.wait_for_paper().expect("the paper is in");
  let result = session.scan();
  session.finish();

  assert!(
    matches!(result, Err(ScannerProblem::ConnectionLost { .. })),
    "{result:?}"
  );
  assert_eq!(
    finishes.load(Ordering::SeqCst),
    0,
    "no FIN to the dead connection"
  );
}

#[test]
fn a_connection_lost_after_the_last_reconnect_gets_no_finish() {
  let finishes = Arc::new(AtomicUsize::new(0));
  let mut connections = vec![timing_out(
    FakeScanner::ds80w(),
    EXCHANGES_BEFORE_THE_BREAK,
    &finishes,
  )];
  // Every reconnection opens, then loses the connection at the first poll.
  for _ in 0..4 {
    connections.push(timing_out(
      FakeScanner::ds80w(),
      EXCHANGES_TO_OPEN,
      &finishes,
    ));
  }
  let session =
    ScanSession::over_connections(connections, POLL).expect("the first connection opens");

  let result = session.wait_for_paper();
  session.finish();

  assert!(
    matches!(result, Err(ScannerProblem::ConnectionLost { .. })),
    "{result:?}"
  );
  assert!(session.recording().contains("attempt 4 of 4"));
  assert_eq!(
    finishes.load(Ordering::SeqCst),
    0,
    "no FIN to the dead connection"
  );
}

/// A connection made at once over `transport`, with an interrupt that does nothing.
fn made_at_once(transport: Box<dyn Transport + Send>) -> Connect {
  Box::new(move || Ok(Connection::ready(transport)))
}

/// Runs `wait_for_paper` on its own thread; the result arrives on the receiver.
fn waiting(session: &Arc<ScanSession>) -> mpsc::Receiver<Result<(), ScannerProblem>> {
  let session = Arc::clone(session);
  let (sender, receiver) = mpsc::channel();
  thread::spawn(move || {
    let _ = sender.send(session.wait_for_paper());
  });
  receiver
}

/// How long a stuck connect or read would block if nothing interrupted it.
const STUCK: Duration = Duration::from_secs(5);

#[test]
fn cancelling_while_the_scanner_is_being_connected_returns_at_once() {
  let (connecting, connect_started) = mpsc::channel();
  // The reconnect's TCP connect hangs, as to a scanner that does not answer.
  let hanging: Connect = Box::new(move || {
    let _ = connecting.send(());
    thread::sleep(STUCK);
    Err(ScannerProblem::NotReachable {
      detail: "connect timed out".to_string(),
    })
  });
  let session = ScanSession::over_connectors(
    vec![made_at_once(breaking_after_three_polls()), hanging],
    POLL,
  )
  .expect("the first connection opens");

  let result = waiting(&session);
  connect_started
    .recv_timeout(Duration::from_secs(10))
    .expect("the reconnect starts connecting");
  let cancelled_at = Instant::now();
  session.cancel();
  let result = result
    .recv_timeout(Duration::from_secs(10))
    .expect("the wait returns");

  assert!(
    matches!(result, Err(ScannerProblem::Cancelled)),
    "{result:?}"
  );
  assert!(
    cancelled_at.elapsed() < Duration::from_secs(1),
    "returned {:?} after cancel",
    cancelled_at.elapsed()
  );
}

/// The connection's socket: reads block until `cut` is called, as
/// `shutdown(Both)` on a real socket makes them fail at once.
#[derive(Default)]
struct Socket {
  cut: Mutex<bool>,
  changed: Condvar,
}

impl Socket {
  fn cut(&self) {
    *self.cut.lock().expect("socket lock") = true;
    self.changed.notify_all();
  }

  fn is_cut(&self) -> bool {
    *self.cut.lock().expect("socket lock")
  }
}

/// A scanner that accepted the connection and never answers: every exchange
/// blocks until the socket is cut, at most `STUCK`.
struct SilentScanner {
  socket: Arc<Socket>,
  started: mpsc::Sender<()>,
}

impl Transport for SilentScanner {
  fn exchange(&mut self, _request: &[u8], _reply_length: usize) -> Result<Vec<u8>, TransportError> {
    let _ = self.started.send(());
    let cut = self.socket.cut.lock().expect("socket lock");
    let _ = self
      .socket
      .changed
      .wait_timeout_while(cut, STUCK, |cut| !*cut)
      .expect("socket lock");
    Err(TransportError::Io(std::io::Error::new(
      std::io::ErrorKind::ConnectionAborted,
      "the socket was shut down",
    )))
  }
}

/// A connection whose interrupt cuts `socket`.
fn cut_by_interrupt(transport: Box<dyn Transport + Send>, socket: &Arc<Socket>) -> Connect {
  let socket = Arc::clone(socket);
  Box::new(move || {
    Ok(Connection {
      interrupt: Box::new(move || socket.cut()),
      greeting: Box::new(move || Ok(transport)),
    })
  })
}

#[test]
fn cancelling_while_the_scanner_is_locked_and_asked_returns_at_once() {
  let socket = Arc::new(Socket::default());
  let (started, exchange_started) = mpsc::channel();
  let silent = Box::new(SilentScanner {
    socket: Arc::clone(&socket),
    started,
  });
  let session = ScanSession::over_connectors(
    vec![
      made_at_once(breaking_after_three_polls()),
      cut_by_interrupt(silent, &socket),
    ],
    POLL,
  )
  .expect("the first connection opens");

  let result = waiting(&session);
  exchange_started
    .recv_timeout(Duration::from_secs(10))
    .expect("the reconnect asks the scanner for its lock");
  let cancelled_at = Instant::now();
  session.cancel();
  let result = result
    .recv_timeout(Duration::from_secs(10))
    .expect("the wait returns");

  assert!(
    matches!(result, Err(ScannerProblem::Cancelled)),
    "{result:?}"
  );
  assert!(
    cancelled_at.elapsed() < Duration::from_secs(1),
    "returned {:?} after cancel",
    cancelled_at.elapsed()
  );
  assert!(socket.is_cut(), "cancel shut the connection down");
}

#[test]
fn cancelling_an_open_session_leaves_its_connection_for_the_finish() {
  let socket = Arc::new(Socket::default());
  let session = ScanSession::over_connectors(
    vec![cut_by_interrupt(Box::new(FakeScanner::ds80w()), &socket)],
    POLL,
  )
  .expect("the connection opens");

  let result = waiting(&session);
  thread::sleep(Duration::from_millis(50));
  session.cancel();
  let result = result
    .recv_timeout(Duration::from_secs(10))
    .expect("the wait returns");
  session.finish();

  assert!(
    matches!(result, Err(ScannerProblem::Cancelled)),
    "{result:?}"
  );
  assert!(
    !socket.is_cut(),
    "a connected session is not cut: FIN still releases the scanner"
  );
  assert!(session.recording().contains(&hex(b"FIN x0000000")));
}

#[test]
fn cancelling_while_a_silent_scanner_is_greeted_shuts_the_socket_down() {
  let listener = TcpListener::bind("127.0.0.1:0").expect("a free port");
  let address = listener.local_addr().expect("its address").to_string();
  // Accepts the connection and never sends the scanner's welcome.
  let accepted = thread::spawn(move || listener.accept().map(|(stream, _)| stream));
  let session = ScanSession::new(address);
  let opening = Arc::clone(&session);
  let (sender, opened) = mpsc::channel();
  thread::spawn(move || {
    let _ = sender.send(opening.open());
  });
  let _silent = accepted
    .join()
    .expect("the listener thread ends")
    .expect("the session connects");
  thread::sleep(Duration::from_millis(100));

  let cancelled_at = Instant::now();
  session.cancel();
  let result = opened
    .recv_timeout(Duration::from_secs(10))
    .expect("the open returns");

  assert!(
    matches!(result, Err(ScannerProblem::Cancelled)),
    "{result:?}"
  );
  assert!(
    cancelled_at.elapsed() < Duration::from_secs(1),
    "returned {:?} after cancel",
    cancelled_at.elapsed()
  );
}
