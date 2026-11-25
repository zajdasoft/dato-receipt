import Foundation
import Observation

@MainActor
@Observable
final class ScannerViewModel {
  private(set) var scanner: ScannerInfo?
  var networkName = ""
  var password = ""
  private(set) var isJoining = false

  private let provider: any ReceiptDataProvider

  init(provider: any ReceiptDataProvider) {
    self.provider = provider
  }

  var canJoinNetwork: Bool {
    !networkName.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isJoining
  }

  var stateLabel: LocalizedStringResource? {
    guard let scanner else {
      return nil
    }
    switch scanner.state {
    case .ready:
      return LocalizedStringResource("scanner.state.ready")
    }
  }

  var powerSourceLabel: LocalizedStringResource? {
    guard let scanner else {
      return nil
    }
    switch scanner.powerSource {
    case .carUsb:
      return LocalizedStringResource("scanner.power.carUsb")
    }
  }

  var connectionLabel: LocalizedStringResource? {
    guard let scanner else {
      return nil
    }
    switch scanner.connection {
    case .scannerWifi:
      return LocalizedStringResource("scanner.connection.scannerWifi")
    }
  }

  var longestReceiptLabel: LocalizedStringResource? {
    guard let scanner else {
      return nil
    }
    let meters = ReceiptFormatting.meters(millimeters: scanner.maximumPaperLengthMillimeters)
    return LocalizedStringResource("scanner.longestReceipt.value \(meters)")
  }

  func load() async {
    scanner = await provider.scannerInfo()
    if networkName.isEmpty, let currentNetwork = await provider.currentNetworkName() {
      networkName = currentNetwork
    }
  }

  func joinNetwork() async {
    guard canJoinNetwork else {
      return
    }
    isJoining = true
    defer { isJoining = false }
    await provider.joinNetwork(name: networkName, password: password)
    password = ""
  }
}
