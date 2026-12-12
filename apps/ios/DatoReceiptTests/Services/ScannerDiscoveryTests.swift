import XCTest
@testable import DatoReceipt

/// Finding the scanner without an address (#21): the last address, the
/// scanner's own Wi-Fi Direct, then the phone's subnets, over a fake link and
/// fake interfaces (R4).
final class ScannerDiscoveryTests: XCTestCase {
  private let link = FakeScannerLink()

  private func makeDiscovery(_ interfaces: [NetworkInterface] = [], parallelism: Int = 32) -> NetworkScannerDiscovery {
    NetworkScannerDiscovery(link: link, interfaces: FakeNetworkInterfaces(interfaces), parallelism: parallelism)
  }

  func testTheRememberedAddressIsTriedFirstAndWins() async {
    link.answering = ["172.20.10.2", "192.168.223.1"]

    let found = await makeDiscovery([FakeNetworkInterfaces.hotspot]).find(remembered: "172.20.10.2")

    XCTAssertEqual(found, "172.20.10.2")
    XCTAssertEqual(link.probedAddresses, ["172.20.10.2"])
  }

  func testWifiDirectIsTriedSecond() async {
    link.answering = ["192.168.223.1"]

    let found = await makeDiscovery([FakeNetworkInterfaces.hotspot]).find(remembered: "172.20.10.2")

    XCTAssertEqual(found, "192.168.223.1")
    XCTAssertEqual(link.probedAddresses, ["172.20.10.2", "192.168.223.1"])
  }

  func testTheKnownAddressesAreNotAskedTwice() async {
    link.answering = []

    _ = await makeDiscovery().find(remembered: "192.168.223.1")

    XCTAssertEqual(link.probedAddresses, ["192.168.223.1"])
  }

  /// #21 review fixes: a check between sweeps asks the known addresses only.
  func testWithoutSweepingOnlyTheKnownAddressesAreAsked() async {
    link.answering = ["172.20.10.3"]

    let found = await makeDiscovery([FakeNetworkInterfaces.hotspot]).find(remembered: "172.20.10.2", sweepingNetworks: false)

    XCTAssertNil(found)
    XCTAssertEqual(link.probedAddresses, ["172.20.10.2", "192.168.223.1"])
  }

  func testOnTheHotspotTheScannerIsFoundBySweepingTheSubnet() async {
    link.answering = ["172.20.10.3"]

    let found = await makeDiscovery([FakeNetworkInterfaces.hotspot]).find(remembered: nil)

    XCTAssertEqual(found, "172.20.10.3")
    XCTAssertEqual(link.probedAddresses.first, "192.168.223.1")
    XCTAssertEqual(link.probeTimeouts.first, NetworkScannerDiscovery.knownAddressTimeout)
    XCTAssertEqual(link.probeTimeouts.last, NetworkScannerDiscovery.sweepTimeout)
  }

  func testTheHotspotSweepCoversItsAddressesWithoutThePhone() {
    let phoneAtOne = NetworkScannerDiscovery.sweepAddresses(of: [FakeNetworkInterfaces.hotspot])
    XCTAssertEqual(phoneAtOne, (2...14).map { "172.20.10.\($0)" })

    let phoneAtFive = NetworkScannerDiscovery.sweepAddresses(
      of: [FakeNetworkInterfaces.interface("bridge100", "172.20.10.5", "255.255.255.240")]
    )
    XCTAssertEqual(phoneAtFive, ([1, 2, 3, 4] + Array(6...14)).map { "172.20.10.\($0)" })
  }

  func testAWiderSubnetIsCappedAtThePhonesOwn24() {
    let addresses = NetworkScannerDiscovery.sweepAddresses(
      of: [FakeNetworkInterfaces.interface("en0", "10.1.2.3", "255.255.0.0")]
    )

    XCTAssertEqual(addresses.count, 253)
    XCTAssertTrue(addresses.allSatisfy { $0.hasPrefix("10.1.2.") }, "\(addresses)")
    XCTAssertFalse(addresses.contains("10.1.2.3"))
    XCTAssertEqual(addresses.first, "10.1.2.1")
    XCTAssertEqual(addresses.last, "10.1.2.254")
  }

  func testTheHotspotIsSweptFirstThenWifiThenTheOthersButNotCellularOrVPN() {
    let addresses = NetworkScannerDiscovery.sweepAddresses(of: [
      FakeNetworkInterfaces.interface("lo0", "127.0.0.1", "255.0.0.0"),
      FakeNetworkInterfaces.interface("pdp_ip0", "10.120.4.9", "255.255.255.0"),
      FakeNetworkInterfaces.interface("en2", "192.168.50.3", "255.255.255.0"),
      FakeNetworkInterfaces.interface("en0", "192.168.1.20", "255.255.255.0"),
      FakeNetworkInterfaces.interface("utun3", "10.8.0.2", "255.255.255.0"),
      FakeNetworkInterfaces.interface("en3", "169.254.10.20", "255.255.0.0"),
      FakeNetworkInterfaces.hotspot,
    ])

    XCTAssertEqual(addresses.first, "172.20.10.2")
    XCTAssertEqual(addresses[13], "192.168.1.1")
    XCTAssertEqual(addresses.last, "192.168.50.254")
    XCTAssertEqual(addresses.count, 13 + 253 + 253)
    XCTAssertFalse(addresses.contains { $0.hasPrefix("10.") || $0.hasPrefix("127.") || $0.hasPrefix("169.254.") })
  }

  func testTheSameSubnetOnTwoInterfacesIsSweptOnce() {
    let addresses = NetworkScannerDiscovery.sweepAddresses(of: [
      FakeNetworkInterfaces.interface("en0", "192.168.1.20", "255.255.255.0"),
      FakeNetworkInterfaces.interface("en1", "192.168.1.21", "255.255.255.0"),
    ])

    XCTAssertEqual(addresses.count, 252)
    XCTAssertFalse(addresses.contains("192.168.1.20"))
    XCTAssertFalse(addresses.contains("192.168.1.21"))
  }

  func testTinySubnetsHaveNothingToSweep() {
    let addresses = NetworkScannerDiscovery.sweepAddresses(of: [
      FakeNetworkInterfaces.interface("en0", "192.168.1.20", "255.255.255.255"),
      FakeNetworkInterfaces.interface("en1", "192.168.7.20", "255.255.255.254"),
    ])

    XCTAssertEqual(addresses, [])
  }

  func testInTheSweepTheFirstAnswerWinsAndTheRestIsNotAsked() async {
    link.answering = ["192.168.1.40"]

    let found = await makeDiscovery(
      [FakeNetworkInterfaces.interface("en0", "192.168.1.20", "255.255.255.0")],
      parallelism: 8
    ).find(remembered: nil)

    XCTAssertEqual(found, "192.168.1.40")
    XCTAssertLessThan(link.probedAddresses.count, 60, "\(link.probedAddresses)")
  }

  func testNothingAnsweringFindsNothing() async {
    link.answering = []

    let found = await makeDiscovery([FakeNetworkInterfaces.hotspot]).find(remembered: nil)

    XCTAssertNil(found)
    XCTAssertEqual(link.probedAddresses.count, 1 + 13)
  }

  func testCancellingStopsTheSearch() async throws {
    link.answering = []
    let gate = DispatchSemaphore(value: 0)
    link.probeGate = gate
    let discovery = makeDiscovery([FakeNetworkInterfaces.interface("en0", "192.168.1.20", "255.255.255.0")], parallelism: 4)

    let search = Task { await discovery.find(remembered: nil) }
    while !link.events.entries.contains("probe started") {
      try await Task.sleep(for: .milliseconds(5))
    }
    search.cancel()
    for _ in 0..<300 {
      gate.signal()
    }
    let found = await search.value

    XCTAssertNil(found)
    XCTAssertEqual(link.probedAddresses, ["192.168.223.1"])
  }
}
