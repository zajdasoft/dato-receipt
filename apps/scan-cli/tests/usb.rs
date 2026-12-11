//! The `--usb` option on `scan` and `capabilities`: it needs no address, it
//! conflicts with one, and the connection resolves to USB or TCP accordingly.

use clap::Parser;
use scan_cli::{Arguments, Command, Connection, resolve_connection};

#[test]
fn scan_usb_parses_without_an_address() {
  let arguments =
    Arguments::try_parse_from(["scan-cli", "scan", "--usb", "--output", "r.jpg"]).expect("parses");

  match arguments.command {
    Command::Scan { address, usb, .. } => {
      assert_eq!(address, None);
      assert!(usb);
    }
    _ => panic!("expected the scan command"),
  }
}

#[test]
fn capabilities_usb_parses_without_an_address() {
  let arguments = Arguments::try_parse_from(["scan-cli", "capabilities", "--usb"]).expect("parses");

  match arguments.command {
    Command::Capabilities { address, usb } => {
      assert_eq!(address, None);
      assert!(usb);
    }
    _ => panic!("expected the capabilities command"),
  }
}

#[test]
fn scan_needs_an_address_or_usb() {
  let neither = Arguments::try_parse_from(["scan-cli", "scan"]);

  assert!(neither.is_err(), "scan with neither an address nor --usb");
}

#[test]
fn scan_address_and_usb_conflict() {
  let both = Arguments::try_parse_from(["scan-cli", "scan", "192.168.223.1", "--usb"]);

  assert!(both.is_err(), "an address and --usb are mutually exclusive");
}

#[test]
fn capabilities_needs_an_address_or_usb() {
  let neither = Arguments::try_parse_from(["scan-cli", "capabilities"]);

  assert!(neither.is_err(), "capabilities with neither");
}

#[test]
fn the_connection_resolves_to_tcp_or_usb() {
  assert_eq!(
    resolve_connection(Some("192.168.223.1"), false).expect("tcp"),
    Connection::Tcp("192.168.223.1".to_string())
  );
  assert_eq!(
    resolve_connection(None, true).expect("usb"),
    Connection::Usb
  );
  assert!(resolve_connection(None, false).is_err(), "neither");
  assert!(
    resolve_connection(Some("192.168.223.1"), true).is_err(),
    "both"
  );
}
