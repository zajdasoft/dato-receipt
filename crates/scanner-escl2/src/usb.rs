//! The scanner's USB transport: raw ESC/I-2 over the scanner's vendor bulk
//! interface. Unlike the network transport, nothing is wrapped in a frame —
//! the request bytes go straight to the bulk OUT endpoint and the reply comes
//! back from the bulk IN endpoint.
//!
//! The Epson scanner exposes two vendor-class (`0xff`) interfaces: the ESC/I-2
//! scan interface and the "EPSON Utility" (ENPC) interface used for network
//! setup (`docs/ds80w-enpc-protocol.md`). The scan interface is the vendor
//! interface that is not the utility and carries a bulk OUT and a bulk IN
//! endpoint; its endpoint addresses are discovered, never hard-coded.
//!
//! The framing, the device and interface selection and the packet rounding are
//! pure and tested here with a fake pipe; the `nusb`-backed pipe and the
//! enumeration live behind the `usb` feature and are exercised in UAT with the
//! scanner.

use crate::transport::{Transport, TransportError};

/// Epson's USB vendor identifier.
pub const EPSON_VENDOR_ID: u16 = 0x04b8;

// Vendor-specific interface class.
const VENDOR_CLASS: u8 = 0xff;
// The "EPSON Utility" (ENPC) interface is vendor class too, so it is told apart
// from the scan interface by its subclass and protocol.
const UTILITY_SUBCLASS: u8 = 0xaa;
const UTILITY_PROTOCOL: u8 = 0x01;

/// One claimed bulk interface of the scanner: write to its OUT endpoint, read
/// from its IN endpoint.
pub trait BulkPipe {
  /// Writes `data` to the bulk OUT endpoint in one transfer.
  fn write_bulk(&mut self, data: &[u8]) -> Result<(), TransportError>;
  /// Reads one bulk IN transfer, asking for up to `maximum` bytes, and returns
  /// what the scanner sent.
  fn read_bulk(&mut self, maximum: usize) -> Result<Vec<u8>, TransportError>;
}

/// Sends raw ESC/I-2 over a bulk pipe. An empty request is a read-only
/// exchange and writes nothing (a zero-length bulk OUT would reach the scanner
/// as a zero-length packet); a zero reply length reads nothing. Bytes read
/// beyond the requested length are kept for the next exchange.
pub struct UsbTransport<P: BulkPipe> {
  pipe: P,
  surplus: Vec<u8>,
}

impl<P: BulkPipe> UsbTransport<P> {
  /// Wraps a claimed bulk pipe as a transport.
  pub fn new(pipe: P) -> Self {
    UsbTransport {
      pipe,
      surplus: Vec::new(),
    }
  }
}

impl<P: BulkPipe> Transport for UsbTransport<P> {
  fn exchange(&mut self, request: &[u8], reply_length: usize) -> Result<Vec<u8>, TransportError> {
    if !request.is_empty() {
      self.pipe.write_bulk(request)?;
    }
    if reply_length == 0 {
      return Ok(Vec::new());
    }
    let mut reply = Vec::with_capacity(reply_length);
    let from_surplus = self.surplus.len().min(reply_length);
    reply.extend(self.surplus.drain(..from_surplus));
    while reply.len() < reply_length {
      let chunk = self.pipe.read_bulk(reply_length - reply.len())?;
      if chunk.is_empty() {
        break;
      }
      reply.extend_from_slice(&chunk);
    }
    if reply.len() > reply_length {
      self.surplus = reply.split_off(reply_length);
    }
    Ok(reply)
  }
}

/// Rounds `length` up to a multiple of the endpoint's packet size, which `nusb`
/// requires of a bulk IN request length.
pub fn round_up_to_packet(length: usize, packet_size: usize) -> usize {
  if packet_size == 0 {
    return length;
  }
  length.div_ceil(packet_size) * packet_size
}

/// A connected USB device, enough to recognise and select it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UsbDevice {
  pub vendor_id: u16,
  pub product_id: u16,
  pub product: Option<String>,
  pub serial_number: Option<String>,
  pub bus_address: u8,
}

impl UsbDevice {
  fn describe(&self) -> String {
    let product = self.product.as_deref().unwrap_or("Epson");
    match &self.serial_number {
      Some(serial) => format!("{product} (serial {serial})"),
      None => format!("{product} (address {})", self.bus_address),
    }
  }
}

/// Picks the one Epson device (vendor `0x04b8`) and returns its index, or a
/// typed error when none or several are connected.
pub fn choose_epson(devices: &[UsbDevice]) -> Result<usize, TransportError> {
  let epsons: Vec<usize> = devices
    .iter()
    .enumerate()
    .filter(|(_, device)| device.vendor_id == EPSON_VENDOR_ID)
    .map(|(index, _)| index)
    .collect();
  match epsons.as_slice() {
    [] => Err(TransportError::NoUsbDevice),
    [index] => Ok(*index),
    _ => Err(TransportError::SeveralUsbDevices(
      epsons
        .iter()
        .filter_map(|&index| devices.get(index))
        .map(UsbDevice::describe)
        .collect(),
    )),
  }
}

/// One interface of a device, flattened for selection.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InterfaceLayout {
  pub number: u8,
  pub class: u8,
  pub subclass: u8,
  pub protocol: u8,
  pub bulk_out: Option<u8>,
  pub bulk_in: Option<u8>,
  pub in_packet_size: usize,
}

/// The chosen scan interface and its two bulk endpoints.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ScanInterface {
  pub number: u8,
  pub bulk_out: u8,
  pub bulk_in: u8,
  pub in_packet_size: usize,
}

/// Picks the ESC/I-2 scan interface: the vendor-class interface that is not the
/// EPSON Utility and carries both a bulk OUT and a bulk IN endpoint.
/// `NoScanInterface` when none qualify; `SeveralScanInterfaces` when more than
/// one does.
pub fn choose_scan_interface(
  interfaces: &[InterfaceLayout],
) -> Result<ScanInterface, TransportError> {
  let mut candidates = interfaces
    .iter()
    .filter_map(|interface| {
      let is_utility =
        interface.subclass == UTILITY_SUBCLASS && interface.protocol == UTILITY_PROTOCOL;
      if interface.class != VENDOR_CLASS || is_utility {
        return None;
      }
      match (interface.bulk_out, interface.bulk_in) {
        (Some(bulk_out), Some(bulk_in)) => Some(ScanInterface {
          number: interface.number,
          bulk_out,
          bulk_in,
          in_packet_size: interface.in_packet_size,
        }),
        _ => None,
      }
    })
    .peekable();
  let first = candidates.next().ok_or(TransportError::NoScanInterface)?;
  if candidates.peek().is_some() {
    let numbers = std::iter::once(first.number)
      .chain(candidates.map(|interface| interface.number))
      .collect();
    return Err(TransportError::SeveralScanInterfaces(numbers));
  }
  Ok(first)
}

#[cfg(feature = "usb")]
mod backend {
  use std::time::Duration;

  use nusb::descriptors::TransferType;
  use nusb::transfer::{Buffer, Bulk, Direction, In, Out, TransferError};
  use nusb::{Device, Endpoint, Interface, MaybeFuture};

  use super::{
    BulkPipe, InterfaceLayout, UsbDevice, UsbTransport, choose_epson, choose_scan_interface,
    round_up_to_packet,
  };
  use crate::transport::TransportError;

  /// A bulk pipe backed by `nusb`: the scan interface's OUT and IN endpoints.
  /// The device and interface are held so the claim lasts as long as the pipe.
  pub struct NusbPipe {
    out: Endpoint<Bulk, Out>,
    input: Endpoint<Bulk, In>,
    in_packet_size: usize,
    timeout: Duration,
    _interface: Interface,
    _device: Device,
  }

  impl BulkPipe for NusbPipe {
    fn write_bulk(&mut self, data: &[u8]) -> Result<(), TransportError> {
      let completion = self.out.transfer_blocking(Buffer::from(data), self.timeout);
      completion.status.map_err(map_transfer_error)?;
      if completion.actual_len != data.len() {
        return Err(TransportError::UsbTransfer(format!(
          "sent {} of {} bytes",
          completion.actual_len,
          data.len()
        )));
      }
      Ok(())
    }

    fn read_bulk(&mut self, maximum: usize) -> Result<Vec<u8>, TransportError> {
      let requested = round_up_to_packet(maximum, self.in_packet_size);
      let completion = self
        .input
        .transfer_blocking(Buffer::new(requested), self.timeout);
      completion.status.map_err(map_transfer_error)?;
      Ok(completion.buffer.into_vec())
    }
  }

  /// Opens the single connected Epson scanner over USB and claims its scan
  /// interface, waiting at most `timeout` for each transfer.
  pub fn open_epson_scanner(timeout: Duration) -> Result<UsbTransport<NusbPipe>, TransportError> {
    let connected: Vec<nusb::DeviceInfo> = nusb::list_devices()
      .wait()
      .map_err(map_open_error)?
      .collect();
    let summaries: Vec<UsbDevice> = connected.iter().map(summarize).collect();
    let index = choose_epson(&summaries)?;
    let chosen = connected.get(index).ok_or(TransportError::NoUsbDevice)?;
    let device = chosen.open().wait().map_err(map_open_error)?;
    let configuration = device
      .active_configuration()
      .map_err(|_| TransportError::NoScanInterface)?;
    let layouts: Vec<InterfaceLayout> = configuration.interfaces().map(layout).collect();
    let scan = choose_scan_interface(&layouts)?;
    let interface = device
      .claim_interface(scan.number)
      .wait()
      .map_err(map_open_error)?;
    let out = interface
      .endpoint::<Bulk, Out>(scan.bulk_out)
      .map_err(map_open_error)?;
    let input = interface
      .endpoint::<Bulk, In>(scan.bulk_in)
      .map_err(map_open_error)?;
    Ok(UsbTransport::new(NusbPipe {
      out,
      input,
      in_packet_size: scan.in_packet_size,
      timeout,
      _interface: interface,
      _device: device,
    }))
  }

  fn summarize(device: &nusb::DeviceInfo) -> UsbDevice {
    UsbDevice {
      vendor_id: device.vendor_id(),
      product_id: device.product_id(),
      product: device.product_string().map(str::to_string),
      serial_number: device.serial_number().map(str::to_string),
      bus_address: device.device_address(),
    }
  }

  fn layout(interface: nusb::descriptors::InterfaceDescriptors) -> InterfaceLayout {
    let descriptor = interface.first_alt_setting();
    let mut bulk_out = None;
    let mut bulk_in = None;
    let mut in_packet_size = 0;
    for endpoint in descriptor.endpoints() {
      if endpoint.transfer_type() != TransferType::Bulk {
        continue;
      }
      match endpoint.direction() {
        Direction::Out => bulk_out = bulk_out.or(Some(endpoint.address())),
        Direction::In if bulk_in.is_none() => {
          bulk_in = Some(endpoint.address());
          in_packet_size = endpoint.max_packet_size();
        }
        Direction::In => {}
      }
    }
    InterfaceLayout {
      number: interface.interface_number(),
      class: descriptor.class(),
      subclass: descriptor.subclass(),
      protocol: descriptor.protocol(),
      bulk_out,
      bulk_in,
      in_packet_size,
    }
  }

  fn map_open_error(error: nusb::Error) -> TransportError {
    match error.kind() {
      nusb::ErrorKind::Busy => TransportError::UsbBusy,
      nusb::ErrorKind::PermissionDenied => TransportError::UsbAccessDenied,
      nusb::ErrorKind::NotFound | nusb::ErrorKind::Disconnected => TransportError::NoUsbDevice,
      _ => TransportError::UsbTransfer(error.to_string()),
    }
  }

  fn map_transfer_error(error: TransferError) -> TransportError {
    match error {
      TransferError::Cancelled => {
        TransportError::UsbTransfer("the scanner did not answer in time".to_string())
      }
      TransferError::Disconnected => TransportError::NoUsbDevice,
      other => TransportError::UsbTransfer(other.to_string()),
    }
  }
}

#[cfg(feature = "usb")]
pub use backend::{NusbPipe, open_epson_scanner};

#[cfg(test)]
mod tests {
  use std::collections::VecDeque;

  use super::*;

  #[derive(Default)]
  struct FakePipe {
    writes: Vec<Vec<u8>>,
    reads: VecDeque<Vec<u8>>,
    read_calls: Vec<usize>,
  }

  impl FakePipe {
    fn with_reads(reads: Vec<Vec<u8>>) -> Self {
      FakePipe {
        writes: Vec::new(),
        reads: reads.into(),
        read_calls: Vec::new(),
      }
    }
  }

  impl BulkPipe for FakePipe {
    fn write_bulk(&mut self, data: &[u8]) -> Result<(), TransportError> {
      self.writes.push(data.to_vec());
      Ok(())
    }

    fn read_bulk(&mut self, maximum: usize) -> Result<Vec<u8>, TransportError> {
      self.read_calls.push(maximum);
      Ok(self.reads.pop_front().unwrap_or_default())
    }
  }

  #[test]
  fn a_read_only_exchange_writes_nothing() {
    let mut transport = UsbTransport::new(FakePipe::with_reads(vec![vec![1, 2, 3, 4]]));

    let reply = transport.exchange(&[], 4).expect("reads");

    assert_eq!(reply, vec![1, 2, 3, 4]);
    assert!(
      transport.pipe.writes.is_empty(),
      "an empty request wrote to the bus"
    );
  }

  #[test]
  fn a_write_then_read_sends_the_raw_request_without_a_frame() {
    let mut transport = UsbTransport::new(FakePipe::with_reads(vec![vec![0x06]]));

    let reply = transport.exchange(&[0x1C, b'X'], 1).expect("reads");

    assert_eq!(reply, vec![0x06]);
    assert_eq!(transport.pipe.writes, vec![vec![0x1C, b'X']]);
  }

  #[test]
  fn a_zero_reply_length_reads_nothing() {
    let mut transport = UsbTransport::new(FakePipe::with_reads(vec![]));

    let reply = transport.exchange(&[0x41], 0).expect("no read");

    assert!(reply.is_empty());
    assert_eq!(transport.pipe.writes, vec![vec![0x41]]);
    assert!(
      transport.pipe.read_calls.is_empty(),
      "a zero reply length read from the bus"
    );
  }

  #[test]
  fn a_reply_split_across_packets_is_reassembled() {
    let mut transport = UsbTransport::new(FakePipe::with_reads(vec![vec![1, 2, 3], vec![4, 5]]));

    let reply = transport.exchange(&[], 5).expect("reads");

    assert_eq!(reply, vec![1, 2, 3, 4, 5]);
    assert_eq!(transport.pipe.read_calls, vec![5, 2]);
  }

  #[test]
  fn bytes_beyond_the_reply_length_are_kept_for_the_next_exchange() {
    let mut transport = UsbTransport::new(FakePipe::with_reads(vec![vec![1, 2, 3, 4, 5, 6]]));

    let first = transport.exchange(&[], 4).expect("first");
    let second = transport.exchange(&[], 2).expect("second");

    assert_eq!(first, vec![1, 2, 3, 4]);
    assert_eq!(second, vec![5, 6]);
    assert_eq!(
      transport.pipe.read_calls,
      vec![4],
      "the surplus served the second read"
    );
  }

  #[test]
  fn round_up_to_packet_rounds_to_the_next_multiple() {
    assert_eq!(round_up_to_packet(1, 512), 512);
    assert_eq!(round_up_to_packet(64, 512), 512);
    assert_eq!(round_up_to_packet(512, 512), 512);
    assert_eq!(round_up_to_packet(513, 512), 1024);
    assert_eq!(round_up_to_packet(10, 0), 10);
  }

  fn device(vendor_id: u16, serial: &str) -> UsbDevice {
    UsbDevice {
      vendor_id,
      product_id: 0x016c,
      product: Some("Epson ES-50".to_string()),
      serial_number: Some(serial.to_string()),
      bus_address: 1,
    }
  }

  #[test]
  fn one_epson_is_chosen_and_zero_or_several_are_typed_errors() {
    assert!(matches!(
      choose_epson(&[]),
      Err(TransportError::NoUsbDevice)
    ));
    assert!(matches!(
      choose_epson(&[device(0x1234, "a")]),
      Err(TransportError::NoUsbDevice)
    ));
    assert_eq!(
      choose_epson(&[device(0x1234, "a"), device(EPSON_VENDOR_ID, "b")]).ok(),
      Some(1)
    );
    let several = choose_epson(&[device(EPSON_VENDOR_ID, "b"), device(EPSON_VENDOR_ID, "c")]);
    assert!(
      matches!(&several, Err(TransportError::SeveralUsbDevices(listed)) if listed.len() == 2),
      "{several:?}"
    );
  }

  fn interface(
    number: u8,
    class: u8,
    subclass: u8,
    protocol: u8,
    bulk_out: Option<u8>,
    bulk_in: Option<u8>,
  ) -> InterfaceLayout {
    InterfaceLayout {
      number,
      class,
      subclass,
      protocol,
      bulk_out,
      bulk_in,
      in_packet_size: 512,
    }
  }

  #[test]
  fn the_scan_interface_is_the_vendor_interface_that_is_not_the_utility() {
    // ES-50: interface 0 (ff/ff/ff) scans, interface 1 (ff/aa/01) is the utility.
    let interfaces = vec![
      interface(0, 0xff, 0xff, 0xff, Some(0x01), Some(0x82)),
      interface(1, 0xff, 0xaa, 0x01, Some(0x04), Some(0x85)),
    ];

    let scan = choose_scan_interface(&interfaces).expect("scan interface");

    assert_eq!((scan.number, scan.bulk_out, scan.bulk_in), (0, 0x01, 0x82));
  }

  #[test]
  fn no_vendor_scan_interface_is_a_typed_error() {
    let only_utility = vec![interface(1, 0xff, 0xaa, 0x01, Some(0x04), Some(0x85))];
    let without_bulk = vec![interface(0, 0xff, 0xff, 0xff, None, None)];

    assert!(matches!(
      choose_scan_interface(&only_utility),
      Err(TransportError::NoScanInterface)
    ));
    assert!(matches!(
      choose_scan_interface(&without_bulk),
      Err(TransportError::NoScanInterface)
    ));
  }

  #[test]
  fn several_candidate_scan_interfaces_are_a_typed_error() {
    // Two vendor, non-utility interfaces with bulk endpoints: ambiguous.
    let interfaces = vec![
      interface(0, 0xff, 0xff, 0xff, Some(0x01), Some(0x82)),
      interface(2, 0xff, 0xff, 0xff, Some(0x03), Some(0x84)),
    ];

    assert!(matches!(
      choose_scan_interface(&interfaces),
      Err(TransportError::SeveralScanInterfaces(numbers)) if numbers == vec![0, 2]
    ));
  }
}
