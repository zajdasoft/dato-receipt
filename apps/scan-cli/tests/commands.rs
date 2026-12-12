use std::path::PathBuf;
use std::time::Duration;

use clap::Parser;
use scan_cli::{Arguments, Command, print_capabilities, scan_receipt, scanner_address};
use scanner_escl2::fake::{FakePage, FakeScanner, declare_jpeg_height};
use scanner_escl2::{RecordingTransport, ScanSettings, ScriptedTransport};

fn output_path(name: &str) -> PathBuf {
  let directory = std::env::temp_dir().join(format!("scan-cli-test-{}", std::process::id()));
  std::fs::create_dir_all(&directory).expect("temporary directory");
  directory.join(name)
}

/// A 1700 px wide page at 200 dpi: an 80 mm receipt (630 px) on a dark
/// background, 400 rows of paper followed by 40 rows of background.
fn receipt_page() -> FakePage {
  let (width, rows) = (1700u16, 440u16);
  let pixels: Vec<u8> = (0..u32::from(rows))
    .flat_map(|y| (0..u32::from(width)).map(move |x| if x < 630 && y < 400 { 235 } else { 25 }))
    .collect();
  let mut jpeg = Vec::new();
  jpeg_encoder::Encoder::new(&mut jpeg, 90)
    .encode(&pixels, width, rows, jpeg_encoder::ColorType::Luma)
    .expect("test JPEG encodes");
  let jpeg = declare_jpeg_height(&jpeg, 14_400).expect("test JPEG has a frame header");
  FakePage {
    jpeg,
    width: u32::from(width),
    height: 420,
  }
}

fn settings() -> ScanSettings {
  ScanSettings {
    resolution: 200,
    ..ScanSettings::default()
  }
}

#[test]
fn capabilities_prints_area_minimum_maximum_formats_and_auto_scan() {
  let mut output = Vec::new();

  print_capabilities(FakeScanner::ds80w(), &mut output).expect("capabilities print");

  let text = String::from_utf8(output).expect("text");
  assert!(text.contains("DS-80W"), "{text}");
  assert!(text.contains("215,9 × 355,6 mm"), "standard area: {text}");
  assert!(text.contains("50,8 × 50,8 mm"), "minimum: {text}");
  assert!(text.contains("215,9 × 1828,8 mm"), "maximum: {text}");
  assert!(text.contains("JPEG"), "formats: {text}");
  assert!(text.contains("1–100"), "JPEG quality: {text}");
  assert!(
    text.contains("Automatické skenování po vložení: ano"),
    "auto scan: {text}"
  );
  assert!(text.contains("vlevo"), "alignment: {text}");
}

#[test]
fn scan_waits_for_paper_and_writes_the_cropped_receipt() {
  let path = output_path("receipt.png");
  let fake = FakeScanner::ds80w()
    .with_empty_polls(2)
    .with_page(receipt_page());
  let mut pauses = 0;
  let mut progress = Vec::new();

  scan_receipt(
    fake,
    &settings(),
    &path,
    &mut |_| pauses += 1,
    &mut progress,
  )
  .expect("receipt is scanned");

  let image = image::open(&path).expect("PNG is written");
  assert!(image.width().abs_diff(630) <= 8, "width {}", image.width());
  assert!(
    image.height().abs_diff(400) <= 8,
    "height {}",
    image.height()
  );
  assert_eq!(pauses, 2);
  let progress = String::from_utf8(progress).expect("text");
  assert!(progress.contains("Vložte účtenku"), "{progress}");
}

#[test]
fn scan_writes_jpeg_when_asked_for_by_the_file_name() {
  let path = output_path("receipt.jpg");

  scan_receipt(
    FakeScanner::ds80w().with_page(receipt_page()),
    &settings(),
    &path,
    &mut |_: Duration| {},
    &mut Vec::new(),
  )
  .expect("receipt is scanned");

  let format = image::ImageReader::open(&path)
    .expect("file")
    .with_guessed_format()
    .expect("format")
    .format();
  assert_eq!(format, Some(image::ImageFormat::Jpeg));
}

#[test]
fn a_recorded_scan_replays_without_the_scanner() {
  let recording_path = output_path("exchange.txt");
  {
    let file = std::fs::File::create(&recording_path).expect("recording file");
    let transport = RecordingTransport::new(FakeScanner::ds80w().with_page(receipt_page()), file);
    scan_receipt(
      transport,
      &settings(),
      &output_path("recorded.png"),
      &mut |_| {},
      &mut Vec::new(),
    )
    .expect("receipt is scanned");
  }

  let recording = std::fs::read_to_string(&recording_path).expect("recording is written");
  let replay = ScriptedTransport::from_recording(&recording).expect("recording parses");
  scan_receipt(
    replay,
    &settings(),
    &output_path("replayed.png"),
    &mut |_| {},
    &mut Vec::new(),
  )
  .expect("replay scans");

  let recorded = image::open(output_path("recorded.png")).expect("recorded image");
  let replayed = image::open(output_path("replayed.png")).expect("replayed image");
  assert_eq!(recorded.as_bytes(), replayed.as_bytes());
}

#[test]
fn arguments_name_the_command_the_address_and_the_recording() {
  let arguments = Arguments::try_parse_from([
    "scan-cli",
    "--record",
    "exchange.txt",
    "scan",
    "192.168.223.1",
    "--output",
    "r.png",
    "--quality",
    "80",
  ])
  .expect("arguments parse");

  assert_eq!(arguments.record, Some(PathBuf::from("exchange.txt")));
  match arguments.command {
    Command::Scan {
      address,
      usb,
      output,
      quality,
      resolution,
    } => {
      assert_eq!(address, Some("192.168.223.1".to_string()));
      assert!(!usb);
      assert_eq!(output, PathBuf::from("r.png"));
      assert_eq!(quality, 80);
      assert_eq!(resolution, 300);
    }
    Command::Capabilities { .. } | Command::WifiSetup { .. } => panic!("expected the scan command"),
  }
}

#[test]
fn the_address_gets_the_scanner_port_when_none_is_given() {
  assert_eq!(scanner_address("192.168.223.1"), "192.168.223.1:1865");
  assert_eq!(scanner_address("192.168.223.1:2000"), "192.168.223.1:2000");
}

#[test]
fn wifi_setup_requires_exactly_one_of_open_or_wpa2() {
  // Exactly one is required.
  let neither = Arguments::try_parse_from(["scan-cli", "wifi-setup", "--ssid", "home"]);
  assert!(neither.is_err(), "a security mode is required");

  let both = Arguments::try_parse_from([
    "scan-cli",
    "wifi-setup",
    "--ssid",
    "home",
    "--open",
    "--wpa2",
  ]);
  assert!(both.is_err(), "--open and --wpa2 are mutually exclusive");

  let open = Arguments::try_parse_from(["scan-cli", "wifi-setup", "--ssid", "home", "--open"]);
  assert!(open.is_ok(), "--open alone parses");
}

#[test]
fn wifi_setup_has_no_passphrase_argument() {
  // The passphrase is never a CLI argument — a --password flag must not exist.
  let with_password = Arguments::try_parse_from([
    "scan-cli",
    "wifi-setup",
    "--ssid",
    "home",
    "--wpa2",
    "--password",
    "secret",
  ]);
  assert!(with_password.is_err(), "there is no --password argument");
}
