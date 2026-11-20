//! Epson ESC/I-2 scanner protocol, written from the scanner's observed
//! behaviour (`docs/spikes/2026-11-20-ds80w-network.md`).

pub mod capabilities;
pub mod fake;
pub mod message;
pub mod network;
pub mod recording;
pub mod transport;

pub use capabilities::{
  Alignment, Capabilities, FeederCapabilities, Resolutions, Size, TransferFormat, ValueRange,
};
pub use network::{DEFAULT_PORT, NetworkTransport};
pub use recording::{Exchange, RecordingError, RecordingTransport, ScriptedTransport};
pub use transport::{Transport, TransportError};
