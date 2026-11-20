//! Library side of `scan-cli`: the commands, independent of the network, so
//! they run against a fake scanner in tests.

use std::io::Write;
use std::net::{IpAddr, SocketAddr};
use std::path::{Path, PathBuf};
use std::time::Duration;

use clap::{ArgGroup, Parser, Subcommand};
use image::ImageEncoder;
use scanner_escl2::{
  Alignment, Capabilities, DEFAULT_PORT, ImageError, Resolutions, ScanError, ScanSettings, Scanner,
  SessionError, Size, TransferFormat, Transport, TransportError, crop_to_paper, decode_page,
  scan_parameters,
};
use thiserror::Error;

pub mod enpc;
pub mod wifi_setup;

pub use wifi_setup::{
  DIRECT_ADDRESS, Datagram, Passphrase, Security, UdpDatagram, WifiSetupError, preview_wifi_setup,
  run_wifi_setup, validate_ssid,
};

/// How often the feeder is asked whether paper is in.
pub const POLL_INTERVAL: Duration = Duration::from_millis(500);
const OUTPUT_JPEG_QUALITY: u8 = 90;

/// Drives an Epson ESC/I-2 scanner over its Wi-Fi.
#[derive(Debug, Parser)]
#[command(name = "scan-cli", version)]
pub struct Arguments {
  /// Write every exchange with the scanner to this file.
  #[arg(long, global = true)]
  pub record: Option<PathBuf>,
  #[command(subcommand)]
  pub command: Command,
}

#[derive(Debug, Subcommand)]
pub enum Command {
  /// Print what the scanner reports it can do.
  Capabilities {
    /// Scanner address, e.g. 192.168.223.1 (port 1865 unless given).
    address: String,
  },
  /// Wait for paper, scan it when inserted and save the receipt image.
  Scan {
    /// Scanner address, e.g. 192.168.223.1 (port 1865 unless given).
    address: String,
    /// Where to save the receipt; .png or .jpg.
    #[arg(long, default_value = "uctenka.png")]
    output: PathBuf,
    /// Resolution in dpi, one the scanner lists.
    #[arg(long, default_value_t = 300)]
    resolution: u32,
    /// JPEG quality of the transfer, within the scanner's range.
    #[arg(long, default_value_t = 90)]
    quality: u32,
  },
  /// Join the scanner to a Wi-Fi network, over its own Wi-Fi Direct AP.
  #[command(group(ArgGroup::new("security").required(true).multiple(false)))]
  WifiSetup {
    /// The network the scanner should join.
    #[arg(long)]
    ssid: String,
    /// The network has no password.
    #[arg(long, group = "security")]
    open: bool,
    /// The network is WPA2-PSK; the passphrase is asked for interactively.
    #[arg(long, group = "security")]
    wpa2: bool,
    /// Show the exact packets that would be sent and send nothing (besides the
    /// read-only query that reads the scanner's address).
    #[arg(long)]
    dry_run: bool,
    /// The scanner's address on its Wi-Fi Direct network.
    #[arg(long, default_value = DIRECT_ADDRESS)]
    scanner: String,
  },
}

/// Why a command did not finish.
#[derive(Debug, Error)]
pub enum CommandError {
  #[error(transparent)]
  Session(#[from] SessionError),
  #[error(transparent)]
  Image(#[from] ImageError),
  #[error("saving {path}: {problem}")]
  Save { path: PathBuf, problem: String },
  #[error("writing output: {0}")]
  Output(#[from] std::io::Error),
  #[error(transparent)]
  WifiSetup(#[from] WifiSetupError),
  #[error("--record is not available for wifi-setup")]
  RecordingNotForWifiSetup,
}

/// The size of the saved receipt image.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ScanSummary {
  pub width: u32,
  pub height: u32,
}

/// Adds the scanner's port to an address that has none.
pub fn scanner_address(address: &str) -> String {
  if address.parse::<SocketAddr>().is_ok() {
    return address.to_string();
  }
  match address.parse::<IpAddr>() {
    Ok(IpAddr::V6(ip)) => format!("[{ip}]:{DEFAULT_PORT}"),
    Ok(IpAddr::V4(ip)) => format!("{ip}:{DEFAULT_PORT}"),
    Err(_) if address.contains(':') => address.to_string(),
    Err(_) => format!("{address}:{DEFAULT_PORT}"),
  }
}

/// Reads the scanner's capabilities and prints them to `output`.
pub fn print_capabilities<T: Transport>(
  transport: T,
  output: &mut impl Write,
) -> Result<(), CommandError> {
  let mut scanner = Scanner::open(transport)?;
  let capabilities = scanner.capabilities()?;
  scanner.close()?;
  output.write_all(describe_capabilities(&capabilities).as_bytes())?;
  Ok(())
}

/// Waits for paper, scans it and saves the cropped receipt to `path`.
pub fn scan_receipt<T: Transport>(
  transport: T,
  settings: &ScanSettings,
  path: &Path,
  pause: &mut dyn FnMut(Duration),
  progress: &mut impl Write,
) -> Result<ScanSummary, CommandError> {
  let mut scanner = Scanner::open(transport)?;
  let capabilities = scanner.capabilities()?;
  scan_parameters(&capabilities, settings)?;
  writeln!(
    progress,
    "Vložte účtenku do skeneru, skenování se spustí samo."
  )?;
  scanner.wait_for_paper(POLL_INTERVAL, pause)?;
  writeln!(progress, "Skenuji…")?;
  let page = scanner.scan(&capabilities, settings)?;
  scanner.close()?;
  let receipt = crop_to_paper(&decode_page(&page)?);
  save(&receipt, path)?;
  writeln!(
    progress,
    "Uloženo do {} ({} × {} px).",
    path.display(),
    receipt.width(),
    receipt.height()
  )?;
  Ok(ScanSummary {
    width: receipt.width(),
    height: receipt.height(),
  })
}

fn save(receipt: &scanner_escl2::GrayImage, path: &Path) -> Result<(), CommandError> {
  let failure = |problem: String| CommandError::Save {
    path: path.to_path_buf(),
    problem,
  };
  let extension = path
    .extension()
    .and_then(|extension| extension.to_str())
    .map(str::to_ascii_lowercase);
  let file = std::fs::File::create(path).map_err(|error| failure(error.to_string()))?;
  let writer = std::io::BufWriter::new(file);
  let (width, height, pixels) = (receipt.width(), receipt.height(), receipt.pixels());
  let result = match extension.as_deref() {
    Some("jpg" | "jpeg") => image::codecs::jpeg::JpegEncoder::new_with_quality(
      writer,
      OUTPUT_JPEG_QUALITY,
    )
    .write_image(pixels, width, height, image::ExtendedColorType::L8),
    _ => image::codecs::png::PngEncoder::new(writer).write_image(
      pixels,
      width,
      height,
      image::ExtendedColorType::L8,
    ),
  };
  result.map_err(|error| failure(error.to_string()))
}

/// The capabilities as text for the operator.
pub fn describe_capabilities(capabilities: &Capabilities) -> String {
  let mut text = format!(
    "Skener: {}\n",
    capabilities.product.as_deref().unwrap_or("neuvedeno")
  );
  match &capabilities.feeder {
    Some(feeder) => {
      text.push_str("Podavač:\n");
      text.push_str(&format!(
        "  Standardní oblast: {}\n",
        describe_size(feeder.area)
      ));
      text.push_str(&format!(
        "  Nejmenší papír: {}\n",
        describe_size(feeder.minimum)
      ));
      text.push_str(&format!(
        "  Největší papír: {}\n",
        describe_size(feeder.maximum)
      ));
      text.push_str(&format!(
        "  Zarovnání papíru: {}\n",
        describe_alignment(feeder.alignment)
      ));
      text.push_str(&format!(
        "  Automatické skenování po vložení: {}\n",
        yes_no(feeder.auto_scan)
      ));
      text.push_str(&format!(
        "  Vtažení papíru po vložení: {}\n",
        yes_no(feeder.pre_feed)
      ));
    }
    None => text.push_str("Podavač: skener žádný nehlásí\n"),
  }
  let formats: Vec<String> = capabilities.formats.iter().map(describe_format).collect();
  text.push_str(&format!(
    "Formáty přenosu: {}\n",
    or_unknown(formats.join(", "))
  ));
  let quality = capabilities
    .jpeg_quality
    .map(|range| format!("{}–{}", range.minimum, range.maximum));
  text.push_str(&format!(
    "Kvalita JPEG: {}\n",
    quality.unwrap_or_else(|| "neuvedeno".to_string())
  ));
  let resolutions = match &capabilities.resolutions {
    Some(Resolutions::List(values)) => {
      let values: Vec<String> = values.iter().map(u32::to_string).collect();
      format!("{} dpi", values.join(", "))
    }
    Some(Resolutions::Range(range)) => format!("{}–{} dpi", range.minimum, range.maximum),
    None => "neuvedeno".to_string(),
  };
  text.push_str(&format!("Rozlišení: {resolutions}\n"));
  text
}

fn describe_size(size: Option<Size>) -> String {
  match size {
    Some(size) => format!(
      "{} × {} mm ({} × {} setin palce)",
      millimetres(size.width),
      millimetres(size.height),
      size.width,
      size.height
    ),
    None => "neuvedeno".to_string(),
  }
}

fn millimetres(hundredths_of_inch: u32) -> String {
  format!("{:.1}", f64::from(hundredths_of_inch) * 0.254).replace('.', ",")
}

fn describe_alignment(alignment: Option<Alignment>) -> &'static str {
  match alignment {
    Some(Alignment::Left) => "vlevo",
    Some(Alignment::Center) => "na střed",
    Some(Alignment::Right) => "vpravo",
    None => "neuvedeno",
  }
}

fn describe_format(format: &TransferFormat) -> String {
  match format {
    TransferFormat::Jpeg => "JPEG".to_string(),
    TransferFormat::Raw => "nekomprimovaný".to_string(),
    TransferFormat::Other(code) => code.clone(),
  }
}

fn yes_no(value: bool) -> &'static str {
  if value { "ano" } else { "ne" }
}

fn or_unknown(text: String) -> String {
  if text.is_empty() {
    "neuvedeno".to_string()
  } else {
    text
  }
}

/// A kind, specific message for the operator: what happened and what to do.
pub fn describe_failure(error: &CommandError) -> String {
  match error {
    CommandError::Session(SessionError::Transport(TransportError::Refused))
    | CommandError::Session(SessionError::LockRefused)
    | CommandError::Session(SessionError::Busy) => {
      "Skener teď používá jiné zařízení. Až skončí, spusťte příkaz znovu.".to_string()
    }
    CommandError::Session(SessionError::Transport(TransportError::Io(_))) => {
      "Skener neodpovídá. Zkontrolujte, že je zapnutý a že je počítač připojený k jeho Wi-Fi, a spusťte příkaz znovu."
        .to_string()
    }
    CommandError::Session(SessionError::Scan(scan)) => describe_scan(scan),
    CommandError::Session(SessionError::Unsupported(what)) => format!(
      "Skener tohle nastavení nenabízí ({what}). Hodnoty, které nabízí, vypíše `scan-cli capabilities`."
    ),
    CommandError::Session(other) => format!(
      "Se skenerem jsme se nedomluvili ({other}). Vypněte a zapněte skener a spusťte příkaz znovu; \
       záznam s --record pomůže najít příčinu."
    ),
    CommandError::Image(problem) => format!(
      "Sken se nepodařilo převést na obrázek ({problem}). Vložte účtenku znovu; \
       záznam s --record pomůže najít příčinu."
    ),
    CommandError::Save { path, problem } => format!(
      "Obrázek se nepodařilo uložit do {} ({problem}). Zkontrolujte, že složka existuje a přípona je .png nebo .jpg.",
      path.display()
    ),
    CommandError::Output(problem) => format!("Výpis se nepodařilo zapsat ({problem})."),
    CommandError::WifiSetup(problem) => describe_wifi_setup(problem),
    CommandError::RecordingNotForWifiSetup => {
      "U příkazu wifi-setup se záznam dělat nedá, aby heslo nikdy neskončilo v souboru. \
       Spusťte wifi-setup bez --record."
        .to_string()
    }
  }
}

fn describe_wifi_setup(error: &WifiSetupError) -> String {
  match error {
    WifiSetupError::SsidEmpty => "Zadejte název sítě (--ssid).".to_string(),
    WifiSetupError::SsidTooLong { bytes } => format!(
      "Název sítě je moc dlouhý ({bytes} bajtů). Wi-Fi název smí mít nejvýš 32 bajtů."
    ),
    WifiSetupError::PassphraseLength { length } => format!(
      "Heslo má {length} znaků. Heslo k Wi-Fi WPA2 musí mít 8 až 63 znaků."
    ),
    WifiSetupError::PassphraseCharacters => {
      "Heslo smí mít jen běžné znaky (písmena, číslice a znaménka bez diakritiky).".to_string()
    }
    WifiSetupError::NotReachable => {
      "Skener se neozval. Připojte počítač k Wi-Fi skeneru (DIRECT-…) a spusťte příkaz znovu."
        .to_string()
    }
    WifiSetupError::Refused { step } => format!(
      "Skener odmítl krok „{step}“. Vypněte a zapněte skener, připojte se k jeho Wi-Fi a zkuste to znovu."
    ),
    WifiSetupError::NoReply { step } => format!(
      "Skener nepotvrdil krok „{step}“. Zůstaňte na Wi-Fi skeneru a spusťte příkaz znovu."
    ),
    WifiSetupError::DidNotLeave => {
      "Skener nastavení přijal, ale ze své Wi-Fi zatím neodešel. Zkontrolujte, že síť existuje a heslo sedí, a zkuste to znovu."
        .to_string()
    }
    WifiSetupError::Datagram(problem) => format!(
      "Se skenerem se nepodařilo spojit ({problem}). Připojte počítač k Wi-Fi skeneru a spusťte příkaz znovu."
    ),
    WifiSetupError::Prompt(problem) => {
      format!("Heslo se nepodařilo načíst ({problem}). Spusťte příkaz znovu v terminálu.")
    }
    WifiSetupError::Progress(problem) => format!("Výpis se nepodařilo zapsat ({problem})."),
  }
}

fn describe_scan(error: &ScanError) -> String {
  match error {
    ScanError::NoPaper => {
      "Ve skeneru není papír. Vložte účtenku a spusťte skenování znovu.".to_string()
    }
    ScanError::PaperJam => {
      "Papír se ve skeneru zasekl. Otevřete kryt, vyjměte papír a zkuste to znovu.".to_string()
    }
    ScanError::CoverOpen => {
      "Kryt skeneru je otevřený. Zavřete ho a spusťte skenování znovu.".to_string()
    }
    ScanError::Cancelled => {
      "Skenování bylo na skeneru zrušeno. Pro nový sken spusťte příkaz znovu.".to_string()
    }
    other => format!("Skener sken nedokončil ({other}). Vložte účtenku znovu a spusťte skenování."),
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn hundredths_of_an_inch_print_as_millimetres_with_a_comma() {
    assert_eq!(millimetres(850), "215,9");
    assert_eq!(millimetres(7200), "1828,8");
    assert_eq!(millimetres(200), "50,8");
  }

  #[test]
  fn an_ipv6_address_gets_brackets_and_the_port() {
    assert_eq!(scanner_address("fe80::1"), "[fe80::1]:1865");
    assert_eq!(scanner_address("scanner.local"), "scanner.local:1865");
  }

  #[test]
  fn missing_capabilities_print_as_unknown() {
    let text = describe_capabilities(&Capabilities::default());

    assert!(text.contains("Skener: neuvedeno"), "{text}");
    assert!(text.contains("Podavač: skener žádný nehlásí"), "{text}");
  }

  #[test]
  fn failures_say_what_to_do_and_never_error() {
    let failures = [
      CommandError::Session(SessionError::Busy),
      CommandError::Session(SessionError::Scan(ScanError::PaperJam)),
      CommandError::Session(SessionError::Transport(TransportError::Io(
        std::io::Error::other("timeout"),
      ))),
      CommandError::Session(SessionError::Unsupported("150 dpi".to_string())),
    ];

    for failure in &failures {
      let message = describe_failure(failure);
      assert!(!message.to_lowercase().contains("chyba"), "{message}");
      assert!(!message.to_lowercase().contains("error"), "{message}");
    }
  }
}
