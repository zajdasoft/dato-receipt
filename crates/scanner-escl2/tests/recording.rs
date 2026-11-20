use scanner_escl2::fake::FakeScanner;
use scanner_escl2::{RecordingTransport, Scanner, ScriptedTransport};

#[test]
fn a_recorded_exchange_replays_to_the_same_capabilities() {
  let mut recording = Vec::new();
  let original = {
    let mut scanner = Scanner::open(RecordingTransport::new(
      FakeScanner::ds80w(),
      &mut recording,
    ))
    .expect("scanner opens");
    let capabilities = scanner.capabilities().expect("capabilities are read");
    scanner.close().expect("session closes");
    capabilities
  };

  let text = String::from_utf8(recording).expect("recording is text");
  let replay = ScriptedTransport::from_recording(&text).expect("recording parses");
  let mut scanner = Scanner::open(replay).expect("replayed scanner opens");
  let replayed = scanner
    .capabilities()
    .expect("replayed capabilities are read");
  let replay = scanner.close().expect("replayed session closes");

  assert_eq!(replayed, original);
  assert!(replay.is_finished(), "every recorded exchange was replayed");
}

#[test]
fn a_replay_refuses_a_request_that_differs_from_the_recording() {
  let replay = ScriptedTransport::from_recording(
    "> 1c58 1\n< 06\n> 494e464f7830303030303030 64\n< 494e464f7830303030303030\n",
  )
  .expect("recording parses");
  let mut scanner = Scanner::open(replay).expect("replayed scanner opens");

  let result = scanner.feeder_state();

  assert!(result.is_err());
}
