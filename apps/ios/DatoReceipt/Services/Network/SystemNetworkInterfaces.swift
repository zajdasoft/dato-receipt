import Foundation

/// The phone's IPv4 interfaces that are up, from `getifaddrs`.
struct SystemNetworkInterfaces: NetworkInterfaceList {
  func interfaces() -> [NetworkInterface] {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0, let first else {
      return []
    }
    defer { freeifaddrs(first) }
    var result: [NetworkInterface] = []
    for entry in sequence(first: first, next: { $0.pointee.ifa_next }).map(\.pointee) {
      guard entry.ifa_flags & UInt32(IFF_UP) != 0,
        let address = entry.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET),
        let netmask = entry.ifa_netmask
      else {
        continue
      }
      result.append(
        NetworkInterface(name: String(cString: entry.ifa_name), address: Self.ipv4(address), netmask: Self.ipv4(netmask))
      )
    }
    return result
  }

  /// The netmask's family is not always set (BSD), so only the address's family is checked.
  private static func ipv4(_ socketAddress: UnsafeMutablePointer<sockaddr>) -> IPv4Address {
    socketAddress.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { internet in
      IPv4Address(UInt32(bigEndian: internet.pointee.sin_addr.s_addr))
    }
  }
}
