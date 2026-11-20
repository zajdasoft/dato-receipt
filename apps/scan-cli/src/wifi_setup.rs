//! Joining the DS-80W to a station-mode Wi-Fi network over its Wi-Fi Direct AP,
//! the proven plaintext cableless flow (`docs/ds80w-enpc-protocol.md`):
//! reachability + MAC, unlock, write, commit, then watch the scanner leave
//! Wi-Fi Direct. The flow runs against a [`Datagram`] seam, so the test suite
//! drives it with a fake and never a real scanner or socket.

use std::io::Write;
use std::net::UdpSocket;
use std::time::Duration;

use thiserror::Error;

use crate::enpc::{
  self, DEVICE_CABLELESS, DEVICE_NETWORK_INTERFACE, FUNCTION_CABLELESS_CAPABILITY,
  FUNCTION_CABLELESS_WRITE, FUNCTION_LOCK, SecurityMode, TYPE_COMMAND, TYPE_QUERY, TYPE_SET,
};

/// The scanner's fixed address on its own Wi-Fi Direct network.
pub const DIRECT_ADDRESS: &str = "192.168.223.1:3289";

const RETRY_PAUSE: Duration = Duration::from_millis(500);
const POLL_PAUSE: Duration = Duration::from_secs(2);
const REACHABILITY_ATTEMPTS: usize = 4;
const UNLOCK_ATTEMPTS: usize = 6;
const WRITE_ATTEMPTS: usize = 6;
const COMMIT_ATTEMPTS: usize = 4;
const LEAVE_POLLS: usize = 12;
/// How many reachability polls in a row must find the scanner gone before the
/// departure is believed — single dropped replies are expected on Wi-Fi Direct.
const DEPARTURE_CONFIRMATIONS: usize = 3;

const MINIMUM_PASSPHRASE_LENGTH: usize = 8;
const MAXIMUM_PASSPHRASE_LENGTH: usize = 63;
const MAXIMUM_SSID_BYTES: usize = enpc::SSID_FIELD_LENGTH;

/// Sends one ENPC datagram and waits for one reply. `Ok(None)` means nothing
/// came back within the read timeout — the caller retries, because replies on
/// Wi-Fi Direct are intermittent.
pub trait Datagram {
  fn exchange(&mut self, request: &[u8]) -> Result<Option<Vec<u8>>, DatagramError>;
}

/// A problem moving a datagram to or from the scanner.
#[derive(Debug, Error)]
#[error("talking to the scanner failed: {0}")]
pub struct DatagramError(#[from] pub std::io::Error);

/// The real transport: a UDP socket connected to the scanner on Wi-Fi Direct.
pub struct UdpDatagram {
  socket: UdpSocket,
}

impl UdpDatagram {
  /// Binds a local socket and points it at `address` (`host:port`), with
  /// `timeout` as the per-reply read timeout.
  pub fn connect(address: &str, timeout: Duration) -> Result<Self, DatagramError> {
    let socket = UdpSocket::bind("0.0.0.0:0")?;
    socket.connect(address)?;
    socket.set_read_timeout(Some(timeout))?;
    Ok(UdpDatagram { socket })
  }
}

impl Datagram for UdpDatagram {
  fn exchange(&mut self, request: &[u8]) -> Result<Option<Vec<u8>>, DatagramError> {
    self.socket.send(request)?;
    let mut buffer = [0u8; 2048];
    match self.socket.recv(&mut buffer) {
      Ok(length) => Ok(Some(buffer[..length].to_vec())),
      Err(error)
        if matches!(
          error.kind(),
          std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut
        ) =>
      {
        Ok(None)
      }
      Err(error) => Err(DatagramError(error)),
    }
  }
}

/// A WPA2 passphrase. It carries no `Debug` or `Display`, never enters an error
/// and is never logged, so it cannot leak through a formatting call.
pub struct Passphrase(String);

impl Passphrase {
  /// Accepts an 8–63 character passphrase of printable ASCII (the WPA2-PSK
  /// range). The value itself never appears in the returned error.
  pub fn new(value: String) -> Result<Self, WifiSetupError> {
    let length = value.chars().count();
    if !(MINIMUM_PASSPHRASE_LENGTH..=MAXIMUM_PASSPHRASE_LENGTH).contains(&length) {
      return Err(WifiSetupError::PassphraseLength { length });
    }
    if !value
      .bytes()
      .all(|byte| byte.is_ascii_graphic() || byte == b' ')
    {
      return Err(WifiSetupError::PassphraseCharacters);
    }
    Ok(Passphrase(value))
  }

  fn as_bytes(&self) -> &[u8] {
    self.0.as_bytes()
  }
}

/// How the target network is secured.
pub enum Security {
  Open,
  Wpa2(Passphrase),
}

/// Why `wifi-setup` did not finish. No variant carries the passphrase.
#[derive(Debug, Error)]
pub enum WifiSetupError {
  #[error("the network name is empty")]
  SsidEmpty,
  #[error("the network name is {bytes} bytes, over the 32-byte limit")]
  SsidTooLong { bytes: usize },
  #[error("the passphrase is {length} characters, outside the 8–63 range")]
  PassphraseLength { length: usize },
  #[error("the passphrase has characters that are not printable ASCII")]
  PassphraseCharacters,
  #[error("the scanner did not answer on its Wi-Fi Direct network")]
  NotReachable,
  #[error("the scanner refused the {step} step")]
  Refused { step: &'static str },
  #[error("the scanner did not confirm the {step} step")]
  NoReply { step: &'static str },
  #[error("the scanner did not leave Wi-Fi Direct after the write was committed")]
  DidNotLeave,
  #[error(transparent)]
  Datagram(#[from] DatagramError),
  #[error("reading the passphrase: {0}")]
  Prompt(std::io::Error),
  #[error("writing progress: {0}")]
  Progress(#[from] std::io::Error),
}

/// Checks a network name before it is written: not empty, at most 32 bytes.
pub fn validate_ssid(ssid: &str) -> Result<(), WifiSetupError> {
  if ssid.is_empty() {
    return Err(WifiSetupError::SsidEmpty);
  }
  let bytes = ssid.len();
  if bytes > MAXIMUM_SSID_BYTES {
    return Err(WifiSetupError::SsidTooLong { bytes });
  }
  Ok(())
}

/// Joins the scanner to `ssid` with `security`, over the cableless ENPC flow.
///
/// `pause` is called between retries and poll rounds, so the suite can run
/// without really sleeping. `progress` receives the Czech lines the operator
/// sees. Success is the scanner leaving Wi-Fi Direct — the join to the target
/// network is confirmed in UAT.
pub fn run_wifi_setup<D: Datagram>(
  datagram: &mut D,
  ssid: &str,
  security: &Security,
  pause: &mut dyn FnMut(Duration),
  progress: &mut impl Write,
) -> Result<(), WifiSetupError> {
  validate_ssid(ssid)?;

  writeln!(progress, "Looking for the scanner on its Wi-Fi…")?;
  let mac = discover_mac(datagram, pause)?;

  writeln!(progress, "Opening the scanner's setup…")?;
  match send_until(
    datagram,
    &enpc::unlock(&mac),
    (TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK),
    UNLOCK_ATTEMPTS,
    pause,
  )? {
    StepOutcome::Confirmed(_) => {}
    StepOutcome::Refused => return Err(WifiSetupError::Refused { step: "unlock" }),
    StepOutcome::Silent => return Err(WifiSetupError::NoReply { step: "unlock" }),
  }

  writeln!(progress, "Sending the scanner the network {ssid}…")?;
  let write = write_frame(ssid, security);
  match send_until(
    datagram,
    &write,
    (TYPE_COMMAND, DEVICE_CABLELESS, FUNCTION_CABLELESS_WRITE),
    WRITE_ATTEMPTS,
    pause,
  )? {
    StepOutcome::Confirmed(_) => {}
    // Do not commit a write the scanner never confirmed; the staged value
    // clears on the lock timeout, so nothing is left behind.
    StepOutcome::Refused => {
      return Err(WifiSetupError::Refused {
        step: "network write",
      });
    }
    StepOutcome::Silent => {
      return Err(WifiSetupError::NoReply {
        step: "network write",
      });
    }
  }

  // From here the write is staged. A commit that takes makes the scanner leave
  // Wi-Fi Direct, so every later send can time out or fail at the socket — both
  // are expected, not errors. Only an explicit refusal is still a failure.
  writeln!(progress, "Committing the setup…")?;
  send_commit(datagram, &mac, pause)?;

  writeln!(progress, "Waiting for the scanner to leave its Wi-Fi…")?;
  if scanner_left(datagram, pause) {
    writeln!(
      progress,
      "Done. The scanner left its Wi-Fi and is joining {ssid}."
    )?;
    Ok(())
  } else {
    Err(WifiSetupError::DidNotLeave)
  }
}

fn write_frame(ssid: &str, security: &Security) -> Vec<u8> {
  let (security_mode, passphrase) = match security {
    Security::Open => (SecurityMode::Open, None),
    Security::Wpa2(passphrase) => (SecurityMode::Wpa2Psk, Some(passphrase.as_bytes())),
  };
  enpc::write_wireless(ssid.as_bytes(), security_mode, passphrase)
}

/// Reads the scanner's MAC from the reachability reply (its payload begins with
/// the 6-byte address). A missing or too-short reply means unreachable.
fn discover_mac<D: Datagram>(
  datagram: &mut D,
  pause: &mut dyn FnMut(Duration),
) -> Result<[u8; 6], WifiSetupError> {
  match send_until(
    datagram,
    &enpc::reachability_query(),
    (TYPE_QUERY, DEVICE_CABLELESS, FUNCTION_CABLELESS_CAPABILITY),
    REACHABILITY_ATTEMPTS,
    pause,
  )? {
    StepOutcome::Confirmed(reply) if reply.payload.len() >= 6 => {
      let mut mac = [0u8; 6];
      mac.copy_from_slice(&reply.payload[..6]);
      Ok(mac)
    }
    _ => Err(WifiSetupError::NotReachable),
  }
}

/// Sends the commit. A lost reply or a socket error is not a failure — the
/// scanner may already have left Wi-Fi Direct, which the departure poll checks.
/// Only an explicit refusal stops here.
fn send_commit<D: Datagram>(
  datagram: &mut D,
  mac: &[u8; 6],
  pause: &mut dyn FnMut(Duration),
) -> Result<(), WifiSetupError> {
  let request = enpc::commit(mac);
  for attempt in 0..COMMIT_ATTEMPTS {
    match datagram.exchange(&request) {
      Err(_) => return Ok(()),
      Ok(Some(bytes)) => {
        if let Ok(reply) = enpc::parse(&bytes) {
          if reply.answers(TYPE_SET, DEVICE_NETWORK_INTERFACE, FUNCTION_LOCK) {
            if reply.is_accepted() {
              return Ok(());
            }
            if reply.is_refused() {
              return Err(WifiSetupError::Refused { step: "potvrzení" });
            }
          }
        }
      }
      Ok(None) => {}
    }
    if attempt + 1 < COMMIT_ATTEMPTS {
      pause(RETRY_PAUSE);
    }
  }
  Ok(())
}

/// Polls reachability and reports the scanner gone once it has failed to answer
/// `DEPARTURE_CONFIRMATIONS` times in a row — a single dropped reply (expected
/// on Wi-Fi Direct) does not count as departed. A socket error counts as a
/// missed answer: after the commit the route to the AP can disappear entirely.
fn scanner_left<D: Datagram>(datagram: &mut D, pause: &mut dyn FnMut(Duration)) -> bool {
  let query = enpc::reachability_query();
  let mut consecutive_silent = 0;
  for _ in 0..LEAVE_POLLS {
    pause(POLL_PAUSE);
    let answered = matches!(
      datagram.exchange(&query),
      Ok(Some(bytes))
        if enpc::parse(&bytes).is_ok_and(|reply| {
          reply.answers(TYPE_QUERY, DEVICE_CABLELESS, FUNCTION_CABLELESS_CAPABILITY)
        })
    );
    if answered {
      consecutive_silent = 0;
    } else {
      consecutive_silent += 1;
      if consecutive_silent >= DEPARTURE_CONFIRMATIONS {
        return true;
      }
    }
  }
  false
}

enum StepOutcome {
  Confirmed(enpc::Reply),
  Refused,
  Silent,
}

/// Sends `request` until a reply that answers it is accepted, ignoring stale or
/// unparsable replies, up to `attempts` times. `0xffff` is a definite refusal
/// and stops at once. A socket error before the write is confirmed is a real
/// failure and propagates.
fn send_until<D: Datagram>(
  datagram: &mut D,
  request: &[u8],
  expected: (u8, u8, u16),
  attempts: usize,
  pause: &mut dyn FnMut(Duration),
) -> Result<StepOutcome, WifiSetupError> {
  let (type_byte, device_type, function) = expected;
  for attempt in 0..attempts {
    if let Some(bytes) = datagram.exchange(request)? {
      if let Ok(reply) = enpc::parse(&bytes) {
        if reply.answers(type_byte, device_type, function) {
          if reply.is_accepted() {
            return Ok(StepOutcome::Confirmed(reply));
          }
          if reply.is_refused() {
            return Ok(StepOutcome::Refused);
          }
        }
      }
    }
    if attempt + 1 < attempts {
      pause(RETRY_PAUSE);
    }
  }
  Ok(StepOutcome::Silent)
}

/// A dry run: reads the scanner's MAC (the one read-only query), then prints the
/// unlock, write and commit frames the live run would send, with the passphrase
/// bytes masked. Nothing is written to the scanner.
pub fn preview_wifi_setup<D: Datagram>(
  datagram: &mut D,
  ssid: &str,
  security: &Security,
  pause: &mut dyn FnMut(Duration),
  output: &mut impl Write,
) -> Result<(), WifiSetupError> {
  validate_ssid(ssid)?;
  let mac = discover_mac(datagram, pause)?;
  let secret = match security {
    Security::Open => None,
    Security::Wpa2(passphrase) => Some(passphrase.as_bytes()),
  };
  writeln!(output, "Scanner answered, MAC {}.", hexadecimal(&mac))?;
  writeln!(
    output,
    "A live run would send these three packets (passphrase hidden):"
  )?;
  writeln!(output, "  unlock: {}", hexadecimal(&enpc::unlock(&mac)))?;
  writeln!(
    output,
    "  write:  {}",
    masked(&write_frame(ssid, security), secret)
  )?;
  writeln!(output, "  commit: {}", hexadecimal(&enpc::commit(&mac)))?;
  Ok(())
}

fn hexadecimal(bytes: &[u8]) -> String {
  bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

/// The frame as hex, with the secret's bytes replaced by `**` so the passphrase
/// never reaches the terminal or a redirected file.
fn masked(frame: &[u8], secret: Option<&[u8]>) -> String {
  let full = hexadecimal(frame);
  match secret {
    Some(secret) if !secret.is_empty() => {
      let secret_hex = hexadecimal(secret);
      full.replace(&secret_hex, &"**".repeat(secret.len()))
    }
    _ => full,
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn an_empty_or_oversize_ssid_is_rejected() {
    assert!(matches!(validate_ssid(""), Err(WifiSetupError::SsidEmpty)));
    let long = "x".repeat(33);
    assert!(matches!(
      validate_ssid(&long),
      Err(WifiSetupError::SsidTooLong { bytes: 33 })
    ));
    assert!(validate_ssid("Jiri's phone").is_ok());
  }

  #[test]
  fn a_passphrase_must_be_eight_to_sixty_three_printable_ascii() {
    assert!(matches!(
      Passphrase::new("short".to_string()),
      Err(WifiSetupError::PassphraseLength { length: 5 })
    ));
    assert!(matches!(
      Passphrase::new("x".repeat(64)),
      Err(WifiSetupError::PassphraseLength { length: 64 })
    ));
    assert!(matches!(
      Passphrase::new("héčko tam je".to_string()),
      Err(WifiSetupError::PassphraseCharacters)
    ));
    assert!(Passphrase::new("swordfish".to_string()).is_ok());
  }

  #[test]
  fn a_rejected_passphrase_never_appears_in_the_error_text() {
    // 66 characters, over the 63 limit; its text must not leak the value.
    let value = "secret".repeat(11);
    let problem = Passphrase::new(value).err().expect("too long is rejected");

    assert!(!format!("{problem}").contains("secret"), "{problem}");
  }
}
