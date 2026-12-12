import Foundation

/// The phone's IPv4 interfaces as they are now: `getifaddrs` on the phone
/// (`SystemNetworkInterfaces`), a list in tests (R4).
protocol NetworkInterfaceList: Sendable {
  func interfaces() -> [NetworkInterface]
}

/// One IPv4 address of the phone, on the interface `name` (`en0`, `bridge100`, …).
struct NetworkInterface: Hashable, Sendable {
  let name: String
  let address: IPv4Address
  let netmask: IPv4Address
}

/// An IPv4 address as a number, so subnets can be computed.
struct IPv4Address: Hashable, Sendable, Comparable, CustomStringConvertible {
  let value: UInt32

  init(_ value: UInt32) {
    self.value = value
  }

  /// `"172.20.10.1"`; `nil` for anything that is not four numbers 0–255.
  init?(_ text: String) {
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 4 else {
      return nil
    }
    var value: UInt32 = 0
    for part in parts {
      guard let byte = UInt8(part) else {
        return nil
      }
      value = value << 8 | UInt32(byte)
    }
    self.value = value
  }

  var description: String {
    [24, 16, 8, 0].map { String(value >> UInt32($0) & 0xff) }.joined(separator: ".")
  }

  /// The number of leading one bits, as in a netmask: 28 for 255.255.255.240.
  var prefixLength: Int {
    value.leadingZeroBitCount == 0 ? (~value).leadingZeroBitCount : 0
  }

  static func < (left: IPv4Address, right: IPv4Address) -> Bool {
    left.value < right.value
  }
}
