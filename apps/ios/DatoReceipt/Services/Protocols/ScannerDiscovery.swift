import Foundation

/// Finds the scanner without the user typing an address (R4: `NetworkScanner`
/// knows it only through this protocol).
protocol ScannerDiscovery: Sendable {
  /// The first address where something accepts a connection on the scanner's
  /// port: `remembered` first, then the scanner's own Wi-Fi Direct, then,
  /// when `sweepingNetworks`, the phone's subnets. `nil` when nothing answers
  /// or the task is cancelled.
  func find(remembered: String?, sweepingNetworks: Bool) async -> String?
}

extension ScannerDiscovery {
  /// The full search: the known addresses, then the phone's subnets.
  func find(remembered: String?) async -> String? {
    await find(remembered: remembered, sweepingNetworks: true)
  }
}
