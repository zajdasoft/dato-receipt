use std::process::ExitCode;
use std::time::Duration;

use clap::Parser;
use scan_cli::{
  Arguments, Command, CommandError, Connection, UdpDatagram, check_record_allowed,
  describe_failure, preview_wifi_setup, print_capabilities, resolve_connection, resolve_security,
  run_wifi_setup, scan_receipt, scanner_address, validate_ssid,
};
use scanner_escl2::{NetworkTransport, RecordingTransport, ScanSettings, Transport};

const NETWORK_TIMEOUT: Duration = Duration::from_secs(30);
const USB_TIMEOUT: Duration = Duration::from_secs(30);
const WIFI_REPLY_TIMEOUT: Duration = Duration::from_secs(2);

fn main() -> ExitCode {
  let arguments = Arguments::parse();
  match run(arguments) {
    Ok(()) => ExitCode::SUCCESS,
    Err(failure) => {
      eprintln!("{}", describe_failure(&failure));
      ExitCode::FAILURE
    }
  }
}

fn run(arguments: Arguments) -> Result<(), CommandError> {
  check_record_allowed(&arguments.command, arguments.record.as_deref())?;
  match arguments.command {
    Command::WifiSetup {
      ssid,
      wpa2,
      dry_run,
      scanner,
      ..
    } => run_wifi_setup_command(&ssid, wpa2, dry_run, &scanner),
    Command::Capabilities { address, usb } => {
      let connection = resolve_connection(address.as_deref(), usb)?;
      let transport = open_scan_transport(connection, arguments.record.as_deref())?;
      let mut standard_output = std::io::stdout();
      print_capabilities(transport, &mut standard_output)
    }
    Command::Scan {
      address,
      usb,
      output,
      resolution,
      quality,
    } => {
      let connection = resolve_connection(address.as_deref(), usb)?;
      let transport = open_scan_transport(connection, arguments.record.as_deref())?;
      let settings = ScanSettings {
        resolution,
        jpeg_quality: quality,
        ..ScanSettings::default()
      };
      let mut standard_output = std::io::stdout();
      scan_receipt(
        transport,
        &settings,
        &output,
        &mut std::thread::sleep,
        &mut standard_output,
      )
      .map(|_| ())
    }
  }
}

/// Opens the ESC/I-2 scan session over the chosen connection (TCP or USB),
/// optionally recording it.
fn open_scan_transport(
  connection: Connection,
  record: Option<&std::path::Path>,
) -> Result<Box<dyn Transport>, CommandError> {
  let transport: Box<dyn Transport> = match connection {
    Connection::Tcp(address) => {
      let network = NetworkTransport::connect(&scanner_address(&address), NETWORK_TIMEOUT)
        .map_err(scanner_escl2::SessionError::from)?;
      Box::new(network)
    }
    Connection::Usb => {
      let usb = scanner_escl2::open_epson_scanner(USB_TIMEOUT)
        .map_err(scanner_escl2::SessionError::from)?;
      Box::new(usb)
    }
  };
  match record {
    Some(path) => Ok(Box::new(RecordingTransport::new(
      transport,
      std::fs::File::create(path)?,
    ))),
    None => Ok(transport),
  }
}

fn run_wifi_setup_command(
  ssid: &str,
  wpa2: bool,
  dry_run: bool,
  scanner: &str,
) -> Result<(), CommandError> {
  validate_ssid(ssid)?;
  let security = resolve_security(wpa2, || {
    rpassword::prompt_password(format!("Passphrase for {ssid}: "))
  })?;
  let mut datagram =
    UdpDatagram::connect(scanner, WIFI_REPLY_TIMEOUT).map_err(scan_cli::WifiSetupError::from)?;
  let mut standard_output = std::io::stdout();
  if dry_run {
    preview_wifi_setup(
      &mut datagram,
      ssid,
      &security,
      &mut std::thread::sleep,
      &mut standard_output,
    )?;
  } else {
    run_wifi_setup(
      &mut datagram,
      ssid,
      &security,
      &mut std::thread::sleep,
      &mut standard_output,
    )?;
  }
  Ok(())
}
