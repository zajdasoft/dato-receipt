//! `wifi-setup` driven against a stateful fake scanner: no real scanner, no
//! real socket. The fake answers ENPC the way the DS-80W does on its Wi-Fi
//! Direct AP, and records every request so the exact sequence can be checked.

use std::time::Duration;

use scan_cli::enpc::{
  self, DEVICE_CABLELESS, DEVICE_NETWORK_INTERFACE, FUNCTION_CABLELESS_CAPABILITY,
  FUNCTION_CABLELESS_WRITE, FUNCTION_LOCK, RESULT_ACCEPTED, RESULT_REFUSED, RESULT_STAGED,
  TYPE_COMMAND, TYPE_QUERY, TYPE_SET,
};
use scan_cli::run_wifi_setup;
use scan_cli::wifi_setup::{Datagram, DatagramError, Passphrase, Security, WifiSetupError};

// A fake MAC, never the real scanner's.
const FAKE_MAC: [u8; 6] = [0x02, 0x00, 0x00, 0xab, 0xcd, 0xef];

/// Whether a request (uppercase type) is the given step. `Reply::answers` is for
/// scanner replies (lower-cased type), so request matching is done here.
fn is_step(request: &[u8], type_byte: u8, device_type: u8, function: u16) -> bool {
  let reply = enpc::parse(request).expect("valid ENPC");
  reply.type_byte == type_byte && reply.device_type == device_type && reply.function == function
}

/// How the fake should behave for a given step.
#[derive(Clone, Copy)]
struct Behaviour {
  /// Replies to drop before answering the write, to model flaky UDP.
  drop_before_write: usize,
  /// The result code returned for the write (staged, refused, …).
  write_result: u16,
  /// Whether a committed scanner keeps answering reachability (it should not).
  stay_after_commit: bool,
  /// Once committed, the socket errors instead of timing out — the route to the
  /// AP has gone, as it does on a real Mac after the scanner leaves.
  error_after_commit: bool,
  /// Reachability polls to drop after the commit before answering again, to
  /// model a present-but-flaky scanner (should NOT be read as departed).
  drop_first_polls: usize,
}

impl Default for Behaviour {
  fn default() -> Self {
    Behaviour {
      drop_before_write: 0,
      write_result: RESULT_STAGED,
      stay_after_commit: false,
      error_after_commit: false,
      drop_first_polls: 0,
    }
  }
}

struct FakeScanner {
  behaviour: Behaviour,
  requests: Vec<Vec<u8>>,
  write_drops_left: usize,
  poll_drops_left: usize,
  committed: bool,
  staged_write: Option<Vec<u8>>,
}

impl FakeScanner {
  fn new(behaviour: Behaviour) -> Self {
    FakeScanner {
      behaviour,
      requests: Vec::new(),
      write_drops_left: behaviour.drop_before_write,
      poll_drops_left: behaviour.drop_first_polls,
      committed: false,
      staged_write: None,
    }
  }

  fn gone_error() -> DatagramError {
    DatagramError(std::io::Error::new(
      std::io::ErrorKind::NotConnected,
      "network is unreachable",
    ))
  }

  fn reply(type_byte: u8, device_type: u8, function: u16, result: u16, payload: &[u8]) -> Vec<u8> {
    let mut frame = enpc::encode(
      type_byte.to_ascii_lowercase(),
      device_type,
      function,
      payload,
    );
    frame[10..12].copy_from_slice(&result.to_be_bytes());
    frame
  }
}

impl Datagram for FakeScanner {
  fn exchange(&mut self, request: &[u8]) -> Result<Option<Vec<u8>>, DatagramError> {
    self.requests.push(request.to_vec());
    let parsed = enpc::parse(request).expect("the flow sends valid ENPC");

    if is_step(
      request,
      TYPE_QUERY,
      DEVICE_CABLELESS,
      FUNCTION_CABLELESS_CAPABILITY,
    ) {
      if self.committed {
        if self.behaviour.error_after_commit {
          return Err(Self::gone_error()); // route to the AP is gone
        }
        if self.poll_drops_left > 0 {
          self.poll_drops_left -= 1;
          return Ok(None); // a flaky poll, but the scanner is still here
        }
        if !self.behaviour.stay_after_commit {
          return Ok(None); // left Wi-Fi Direct: silence
        }
      }
      return Ok(Some(Self::reply(
        TYPE_QUERY,
        DEVICE_CABLELESS,
        FUNCTION_CABLELESS_CAPABILITY,
        RESULT_STAGED,
        &[&FAKE_MAC[..], &[0x00, 0x00, 0x02, 0x14]].concat(),
      )));
    }

    if is_step(request, TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK) {
      if parsed.payload.get(6) == Some(&enpc::LOCK_MODE_COMMIT) {
        self.committed = true;
        if self.behaviour.error_after_commit {
          return Err(Self::gone_error()); // the commit took; the AP is gone
        }
      }
      return Ok(Some(Self::reply(
        TYPE_SET,
        DEVICE_NETWORK_INTERFACE,
        FUNCTION_LOCK,
        RESULT_ACCEPTED,
        &[],
      )));
    }

    if is_step(
      request,
      TYPE_COMMAND,
      DEVICE_CABLELESS,
      FUNCTION_CABLELESS_WRITE,
    ) {
      if self.write_drops_left > 0 {
        self.write_drops_left -= 1;
        return Ok(None);
      }
      if self.behaviour.write_result == RESULT_STAGED {
        self.staged_write = Some(parsed.payload.clone());
      }
      return Ok(Some(Self::reply(
        TYPE_COMMAND,
        DEVICE_CABLELESS,
        FUNCTION_CABLELESS_WRITE,
        self.behaviour.write_result,
        &[],
      )));
    }

    Ok(Some(Self::reply(
      parsed.type_byte,
      parsed.device_type,
      parsed.function,
      RESULT_REFUSED,
      &[],
    )))
  }
}

fn run(fake: &mut FakeScanner, ssid: &str, security: &Security) -> Result<Vec<u8>, WifiSetupError> {
  let mut progress = Vec::new();
  run_wifi_setup(fake, ssid, security, &mut |_: Duration| {}, &mut progress)?;
  Ok(progress)
}

/// The sequence of (type, devtype, function) the fake was asked, deduplicated
/// so retries collapse to one step.
fn steps(fake: &FakeScanner) -> Vec<(u8, u8, u16)> {
  let mut steps = Vec::new();
  for request in &fake.requests {
    let reply = enpc::parse(request).expect("valid ENPC");
    let key = (reply.type_byte, reply.device_type, reply.function);
    if steps.last() != Some(&key) {
      steps.push(key);
    }
  }
  steps
}

#[test]
fn an_open_network_runs_reachability_unlock_write_commit_then_leaves() {
  let mut fake = FakeScanner::new(Behaviour::default());

  let progress = run(&mut fake, "DATOTEST", &Security::Open).expect("joins");

  assert_eq!(
    steps(&fake),
    vec![
      (TYPE_QUERY, DEVICE_CABLELESS, FUNCTION_CABLELESS_CAPABILITY),
      (TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK),
      (TYPE_COMMAND, DEVICE_CABLELESS, FUNCTION_CABLELESS_WRITE),
      (TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK),
      (TYPE_QUERY, DEVICE_CABLELESS, FUNCTION_CABLELESS_CAPABILITY),
    ]
  );
  assert!(fake.committed, "the write was committed");
  let text = String::from_utf8(progress).expect("utf-8");
  assert!(text.contains("Done"), "{text}");
}

#[test]
fn the_wpa2_passphrase_reaches_the_write_but_never_the_progress_text() {
  let mut fake = FakeScanner::new(Behaviour::default());
  let security = Security::Wpa2(Passphrase::new("swordfish".to_string()).expect("valid"));

  let progress = run(&mut fake, "Jiri's phone", &security).expect("joins");

  let staged = fake.staged_write.expect("a write was staged");
  // STAMode(1) Channel(1) SSID(32) SecurityMode(1) [len][pass]
  assert_eq!(staged[34], 0x04, "WPA2-PSK");
  assert_eq!(&staged[36..], b"swordfish");
  assert_eq!(&staged[2..14], b"Jiri's phone", "literal apostrophe SSID");
  let text = String::from_utf8(progress).expect("utf-8");
  assert!(
    !text.contains("swordfish"),
    "passphrase must not be shown: {text}"
  );
}

#[test]
fn a_dropped_write_reply_is_retried_until_it_is_confirmed() {
  let mut fake = FakeScanner::new(Behaviour {
    drop_before_write: 2,
    ..Behaviour::default()
  });

  run(&mut fake, "DATOTEST", &Security::Open).expect("joins after retries");

  let writes = fake
    .requests
    .iter()
    .filter(|request| {
      is_step(
        request,
        TYPE_COMMAND,
        DEVICE_CABLELESS,
        FUNCTION_CABLELESS_WRITE,
      )
    })
    .count();
  assert_eq!(writes, 3, "two dropped, one confirmed");
}

#[test]
fn a_commit_that_does_not_make_the_scanner_leave_is_reported() {
  let mut fake = FakeScanner::new(Behaviour {
    stay_after_commit: true,
    ..Behaviour::default()
  });

  let outcome = run(&mut fake, "DATOTEST", &Security::Open);

  assert!(matches!(outcome, Err(WifiSetupError::DidNotLeave)));
  assert!(fake.committed, "the commit was still sent");
}

#[test]
fn a_refused_write_aborts_before_any_commit() {
  let mut fake = FakeScanner::new(Behaviour {
    write_result: RESULT_REFUSED,
    ..Behaviour::default()
  });

  let outcome = run(&mut fake, "DATOTEST", &Security::Open);

  assert!(matches!(outcome, Err(WifiSetupError::Refused { .. })));
  assert!(!fake.committed, "no commit after a refused write");
  let committed = fake.requests.iter().any(|request| {
    is_step(request, TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK)
      && enpc::parse(request).expect("valid").payload.get(6) == Some(&enpc::LOCK_MODE_COMMIT)
  });
  assert!(!committed, "the commit packet was never sent");
}

#[test]
fn a_socket_error_after_the_commit_is_read_as_the_scanner_leaving() {
  // On a real Mac, once the scanner drops its AP the route is gone and the
  // socket errors rather than times out. A confirmed write means that error is
  // the departure, not a failure.
  let mut fake = FakeScanner::new(Behaviour {
    error_after_commit: true,
    ..Behaviour::default()
  });

  let progress = run(&mut fake, "DATOTEST", &Security::Open).expect("reported as joined");

  assert!(fake.committed);
  let text = String::from_utf8(progress).expect("utf-8");
  assert!(text.contains("Done"), "{text}");
}

#[test]
fn a_single_dropped_poll_does_not_report_the_scanner_as_gone() {
  // The scanner is still present but one reachability poll is dropped. That
  // must not be read as departed.
  let mut fake = FakeScanner::new(Behaviour {
    stay_after_commit: true,
    drop_first_polls: 1,
    ..Behaviour::default()
  });

  let outcome = run(&mut fake, "DATOTEST", &Security::Open);

  assert!(matches!(outcome, Err(WifiSetupError::DidNotLeave)));
}

#[test]
fn a_write_reply_that_is_ok_but_not_staged_never_triggers_a_commit() {
  // 0x2000 is an OK code but not the staged confirmation; the write step must
  // require 0x0000, so an ambiguous OK must not let the commit fire.
  let mut fake = FakeScanner::new(Behaviour {
    write_result: RESULT_ACCEPTED,
    ..Behaviour::default()
  });

  let outcome = run(&mut fake, "DATOTEST", &Security::Open);

  assert!(matches!(outcome, Err(WifiSetupError::NoReply { .. })));
  assert!(!fake.committed, "no commit on an un-staged write");
}

#[test]
fn a_scanner_that_never_answers_is_reported_unreachable() {
  struct Silent;
  impl Datagram for Silent {
    fn exchange(&mut self, _request: &[u8]) -> Result<Option<Vec<u8>>, DatagramError> {
      Ok(None)
    }
  }
  let mut progress = Vec::new();
  let outcome = run_wifi_setup(
    &mut Silent,
    "DATOTEST",
    &Security::Open,
    &mut |_: Duration| {},
    &mut progress,
  );

  assert!(matches!(outcome, Err(WifiSetupError::NotReachable)));
}

#[test]
fn a_dry_run_sends_only_the_read_only_query_and_masks_the_passphrase() {
  let mut fake = FakeScanner::new(Behaviour::default());
  let security = Security::Wpa2(Passphrase::new("swordfish".to_string()).expect("valid"));
  let mut output = Vec::new();

  scan_cli::preview_wifi_setup(
    &mut fake,
    "Jiri's phone",
    &security,
    &mut |_: Duration| {},
    &mut output,
  )
  .expect("preview");

  // No unlock, write or commit packet was sent — only the reachability query.
  assert!(
    fake.requests.iter().all(|request| is_step(
      request,
      TYPE_QUERY,
      DEVICE_CABLELESS,
      FUNCTION_CABLELESS_CAPABILITY
    )),
    "a dry run sends only Q 07/0x0000"
  );
  assert!(!fake.committed, "nothing was committed");
  let text = String::from_utf8(output).expect("utf-8");
  assert!(text.contains("write:"), "shows the write packet: {text}");
  assert!(
    !text.contains(&hex("swordfish".as_bytes())),
    "the passphrase bytes must be masked: {text}"
  );
}

fn hex(bytes: &[u8]) -> String {
  bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}
