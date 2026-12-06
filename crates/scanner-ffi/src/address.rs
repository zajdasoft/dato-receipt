//! Where the scanner is and whether it answers there.

use std::net::{IpAddr, SocketAddr, TcpStream, ToSocketAddrs};
use std::time::Duration;

use scanner_escl2::DEFAULT_PORT;

/// The scanner's address on its own Wi-Fi Direct network.
pub const DIRECT_ADDRESS: &str = "192.168.223.1";

/// Adds the scanner's port to an address that has none.
pub fn scanner_address(address: &str) -> String {
  let address = address.trim();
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

/// Opens a TCP connection to the scanner within `timeout`.
pub(crate) fn connect(address: &str, timeout: Duration) -> std::io::Result<TcpStream> {
  let mut last_error = None;
  for socket_address in scanner_address(address).to_socket_addrs()? {
    match TcpStream::connect_timeout(&socket_address, timeout) {
      Ok(stream) => return Ok(stream),
      Err(error) => last_error = Some(error),
    }
  }
  Err(last_error.unwrap_or_else(|| {
    std::io::Error::new(
      std::io::ErrorKind::NotFound,
      format!("{address} resolves to no address"),
    )
  }))
}

/// Whether the scanner accepts a connection at `address` within the timeout.
/// The connection is closed at once, before any scanner message.
#[uniffi::export]
pub fn scanner_is_reachable(address: String, timeout_milliseconds: u32) -> bool {
  connect(
    &address,
    Duration::from_millis(u64::from(timeout_milliseconds)),
  )
  .is_ok()
}

/// The address the app starts with.
#[uniffi::export]
pub fn default_scanner_address() -> String {
  DIRECT_ADDRESS.to_string()
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn an_ipv6_address_gets_brackets_and_the_port() {
    assert_eq!(scanner_address("fe80::1"), "[fe80::1]:1865");
  }
}
