//! Epson ESC/I-2 scanner protocol, written from the scanner's observed
//! behaviour (`docs/spikes/2026-11-20-ds80w-network.md`).

pub mod capabilities;
pub mod message;

pub use capabilities::{
  Alignment, Capabilities, FeederCapabilities, Resolutions, Size, TransferFormat, ValueRange,
};
