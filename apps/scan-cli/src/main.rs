use std::process::ExitCode;
use std::time::Duration;

use clap::Parser;
use scan_cli::{
  Arguments, Command, CommandError, Passphrase, Security, UdpDatagram, describe_failure,
  preview_wifi_setup, print_capabilities, run_wifi_setup, scan_receipt, scanner_address,
  validate_ssid,
};
use scanner_escl2::{NetworkTransport, RecordingTransport, ScanSettings, Transport};

const NETWORK_TIMEOUT: Duration = Duration::from_secs(30);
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
  match arguments.command {
    Command::WifiSetup {
      ssid,
      wpa2,
      dry_run,
      scanner,
      ..
    } => {
      if arguments.record.is_some() {
        return Err(CommandError::RecordingNotForWifiSetup);
      }
      run_wifi_setup_command(&ssid, wpa2, dry_run, &scanner)
    }
    Command::Capabilities { address } => {
      let transport = open_scan_transport(&address, arguments.record.as_deref())?;
      let mut standard_output = std::io::stdout();
      print_capabilities(transport, &mut standard_output)
    }
    Command::Scan {
      address,
      output,
      resolution,
      quality,
    } => {
      let transport = open_scan_transport(&address, arguments.record.as_deref())?;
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

/// Connects the ESC/I-2 scan session over TCP, optionally recording it.
fn open_scan_transport(
  address: &str,
  record: Option<&std::path::Path>,
) -> Result<Box<dyn Transport>, CommandError> {
  let network = NetworkTransport::connect(&scanner_address(address), NETWORK_TIMEOUT)
    .map_err(scanner_escl2::SessionError::from)?;
  match record {
    Some(path) => Ok(Box::new(RecordingTransport::new(
      network,
      std::fs::File::create(path)?,
    ))),
    None => Ok(Box::new(network)),
  }
}

fn run_wifi_setup_command(
  ssid: &str,
  wpa2: bool,
  dry_run: bool,
  scanner: &str,
) -> Result<(), CommandError> {
  validate_ssid(ssid)?;
  let security = if wpa2 {
    let entered = rpassword::prompt_password(format!("Passphrase for {ssid}: "))
      .map_err(scan_cli::WifiSetupError::Prompt)?;
    Security::Wpa2(Passphrase::new(entered)?)
  } else {
    Security::Open
  };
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
