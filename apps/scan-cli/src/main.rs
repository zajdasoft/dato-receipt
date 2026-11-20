use std::process::ExitCode;
use std::time::Duration;

use clap::Parser;
use scan_cli::{
  Arguments, Command, CommandError, describe_failure, print_capabilities, scan_receipt,
  scanner_address,
};
use scanner_escl2::{NetworkTransport, RecordingTransport, ScanSettings, Transport};

const NETWORK_TIMEOUT: Duration = Duration::from_secs(30);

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
  let address = match &arguments.command {
    Command::Capabilities { address } | Command::Scan { address, .. } => scanner_address(address),
  };
  let network = NetworkTransport::connect(&address, NETWORK_TIMEOUT)
    .map_err(scanner_escl2::SessionError::from)?;
  let transport: Box<dyn Transport> = match &arguments.record {
    Some(path) => Box::new(RecordingTransport::new(
      network,
      std::fs::File::create(path)?,
    )),
    None => Box::new(network),
  };
  let mut standard_output = std::io::stdout();
  match arguments.command {
    Command::Capabilities { .. } => print_capabilities(transport, &mut standard_output),
    Command::Scan {
      output,
      resolution,
      quality,
      ..
    } => {
      let settings = ScanSettings {
        resolution,
        jpeg_quality: quality,
        ..ScanSettings::default()
      };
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
