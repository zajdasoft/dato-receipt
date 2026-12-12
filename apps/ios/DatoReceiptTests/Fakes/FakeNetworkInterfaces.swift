import Foundation
@testable import DatoReceipt

/// The phone's network interfaces as a test sets them, in place of `getifaddrs` (R4).
struct FakeNetworkInterfaces: NetworkInterfaceList {
  let list: [NetworkInterface]

  init(_ list: [NetworkInterface] = []) {
    self.list = list
  }

  func interfaces() -> [NetworkInterface] {
    list
  }

  /// `interface("bridge100", "172.20.10.1", "255.255.255.240")`
  static func interface(_ name: String, _ address: String, _ netmask: String) -> NetworkInterface {
    NetworkInterface(
      name: name,
      address: IPv4Address(address) ?? IPv4Address(0),
      netmask: IPv4Address(netmask) ?? IPv4Address(0)
    )
  }

  /// The phone as a Personal Hotspot: `bridge100`, 172.20.10.1/28.
  static let hotspot = interface("bridge100", "172.20.10.1", "255.255.255.240")
}
