//! The seam between the protocol and the wire.

use thiserror::Error;

/// Problems moving bytes to and from the scanner.
#[derive(Debug, Error)]
pub enum TransportError {
  #[error("connection failed: {0}")]
  Io(#[from] std::io::Error),
  #[error("the scanner sent something that is not a scanner frame: {0}")]
  Framing(String),
  #[error("the scanner is in use by someone else")]
  Refused,
  #[error("the request differs from the recording: expected {expected}, got {received}")]
  Unexpected { expected: String, received: String },
  #[error("the recording has no more exchanges")]
  Exhausted,
  #[error("no Epson scanner is connected over USB")]
  NoUsbDevice,
  #[error("several Epson devices are connected over USB: {}", .0.join(", "))]
  SeveralUsbDevices(Vec<String>),
  #[error("the scanner is held by another program over USB")]
  UsbBusy,
  #[error("the operating system did not allow access to the scanner over USB")]
  UsbAccessDenied,
  #[error("the connected Epson device has no ESC/I-2 scan interface over USB")]
  NoScanInterface,
  #[error("the connected Epson device has several candidate scan interfaces over USB: {}", .0.iter().map(u8::to_string).collect::<Vec<_>>().join(", "))]
  SeveralScanInterfaces(Vec<u8>),
  #[error("the USB transfer did not complete: {0}")]
  UsbTransfer(String),
}

/// Sends ESC/I-2 bytes to a scanner and reads its replies. A network
/// transport wraps each exchange in its frame; a USB transport would not.
pub trait Transport {
  /// Sends `request` (which may be empty, to only read) and returns the
  /// reply of up to `reply_length` bytes; nothing is returned when
  /// `reply_length` is zero (the network transport still consumes the
  /// scanner's empty answer frame).
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError>;
}

impl<T: Transport + ?Sized> Transport for Box<T> {
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    (**self).exchange(request, reply_length)
  }
}
