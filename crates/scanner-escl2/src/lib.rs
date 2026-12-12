//! Epson ESC/I-2 scanner protocol, written from the scanner's observed
//! behaviour (`docs/spikes/2026-11-20-ds80w-network.md`).

pub mod capabilities;
pub mod fake;
pub mod message;
pub mod network;
pub mod page_image;
pub mod recording;
pub mod session;
pub mod transport;
pub mod usb;

pub use capabilities::{
  Alignment, Capabilities, FeederCapabilities, Resolutions, Size, TransferFormat, ValueRange,
};
pub use network::{DEFAULT_PORT, NetworkTransport, scanner_address};
pub use page_image::{GrayImage, ImageError, crop_to_paper, decode_page};
pub use recording::{Exchange, RecordingError, RecordingTransport, ScriptedTransport};
pub use session::{
  BusyRetry, FeederState, Gamma, ScanError, ScanSettings, ScannedPage, Scanner, SessionError,
  scan_parameters,
};
pub use transport::{Transport, TransportError};
#[cfg(feature = "usb")]
pub use usb::open_epson_scanner;
pub use usb::{BulkPipe, UsbTransport};
