import Foundation

/// Looks for the DS-80W on the scanner port (1865) over a `ScannerLink`, in
/// order: the last address, `192.168.223.1` (the scanner's own `DIRECT-…`
/// Wi-Fi), then a sweep of the phone's subnets — the Personal Hotspot
/// (`bridge…`) first, then Wi-Fi (`en0`), then the other interfaces; cellular,
/// VPN, loopback and link-local are left out, and each subnet is capped at
/// the phone's own /24. Plain TCP connections only: no broadcast, multicast
/// or Bonjour, so no entitlement. Whether the answer is a scanner is decided
/// by the ESC/I-2 session that follows.
struct NetworkScannerDiscovery: ScannerDiscovery {
  static let wifiDirectAddress = "192.168.223.1"
  static let knownAddressTimeout: Duration = .milliseconds(800)
  static let sweepTimeout: Duration = .milliseconds(300)
  /// Interfaces never swept: loopback, cellular, VPN tunnels.
  static let skippedInterfacePrefixes = ["lo", "pdp_ip", "utun", "ipsec"]

  private let link: any ScannerLink
  private let interfaces: any NetworkInterfaceList
  private let parallelism: Int

  init(link: any ScannerLink, interfaces: any NetworkInterfaceList, parallelism: Int = 32) {
    self.link = link
    self.interfaces = interfaces
    self.parallelism = max(1, parallelism)
  }

  func find(remembered: String?, sweepingNetworks: Bool) async -> String? {
    var known: [String] = []
    for candidate in [remembered, Self.wifiDirectAddress].compactMap({ $0 }) where !known.contains(candidate) {
      known.append(candidate)
    }
    for address in known {
      guard !Task.isCancelled else {
        return nil
      }
      if await probe(address, timeout: Self.knownAddressTimeout) {
        return address
      }
    }
    guard sweepingNetworks, !Task.isCancelled else {
      return nil
    }
    let sweep = Self.sweepAddresses(of: interfaces.interfaces()).filter { !known.contains($0) }
    return await firstAnswer(among: sweep)
  }

  /// Every address to sweep, in order, without the phone's own addresses and without repeats.
  static func sweepAddresses(of interfaces: [NetworkInterface]) -> [String] {
    let own = Set(interfaces.map(\.address))
    var seen = Set<IPv4Address>()
    var addresses: [String] = []
    for interface in ordered(interfaces) where isSwept(interface) {
      for host in hosts(of: interface) where !own.contains(host) && seen.insert(host).inserted {
        addresses.append(host.description)
      }
    }
    return addresses
  }

  /// The hotspot first, then Wi-Fi, then the rest as the system lists them.
  private static func ordered(_ interfaces: [NetworkInterface]) -> [NetworkInterface] {
    let hotspot = interfaces.filter { $0.name.hasPrefix("bridge") }
    let wifi = interfaces.filter { $0.name == "en0" }
    let others = interfaces.filter { !$0.name.hasPrefix("bridge") && $0.name != "en0" }
    return hotspot + wifi + others
  }

  private static func isSwept(_ interface: NetworkInterface) -> Bool {
    let firstByte = interface.address.value >> 24
    let secondByte = interface.address.value >> 16 & 0xff
    let isLoopback = firstByte == 127
    let isLinkLocal = firstByte == 169 && secondByte == 254
    return !isLoopback && !isLinkLocal && !skippedInterfacePrefixes.contains { interface.name.hasPrefix($0) }
  }

  /// The subnet's hosts, network and broadcast addresses left out; wider than /24 is cut to the phone's /24.
  private static func hosts(of interface: NetworkInterface) -> [IPv4Address] {
    let prefixLength = interface.netmask.prefixLength
    guard prefixLength <= 30 else {
      return []
    }
    let mask: UInt32 = prefixLength < 24 ? 0xffff_ff00 : interface.netmask.value
    let network = interface.address.value & mask
    let broadcast = network | ~mask
    return (network + 1..<broadcast).map(IPv4Address.init)
  }

  private func firstAnswer(among addresses: [String]) async -> String? {
    await withTaskGroup(of: String?.self) { group in
      var upcoming = addresses.makeIterator()
      for _ in 0..<parallelism {
        guard let address = upcoming.next() else {
          break
        }
        group.addTask { await probe(address, timeout: Self.sweepTimeout) ? address : nil }
      }
      while let answer = await group.next() {
        if let answer {
          group.cancelAll()
          return answer
        }
        guard !Task.isCancelled else {
          group.cancelAll()
          return nil
        }
        if let address = upcoming.next() {
          group.addTask { await probe(address, timeout: Self.sweepTimeout) ? address : nil }
        }
      }
      return nil
    }
  }

  /// One blocking connection attempt, on a background thread.
  private func probe(_ address: String, timeout: Duration) async -> Bool {
    guard !Task.isCancelled else {
      return false
    }
    let link = link
    return await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .userInitiated).async {
        continuation.resume(returning: link.isReachable(address: address, timeout: timeout))
      }
    }
  }
}
