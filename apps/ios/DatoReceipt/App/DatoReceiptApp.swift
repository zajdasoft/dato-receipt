import SwiftUI

/// The composition root: builds the services and the navigation once. The UI
/// tests pass `--sample-services` to run on the sample services, and the unit
/// tests' host app runs on them too, so no test reaches the network; the app
/// on a phone runs on the real ones.
@main
struct DatoReceiptApp: App {
  @State private var coordinator: AppCoordinator
  private let services: AppServices

  init() {
    let process = ProcessInfo.processInfo
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    switch ServiceChoice(arguments: process.arguments, environment: process.environment) {
    case .sample(let offline, let noStorage):
      services = AppServices.sample(offline: offline, noStorage: noStorage, appVersion: version)
    case .live:
      services = AppServices.live(appVersion: version)
    }
    _coordinator = State(initialValue: AppCoordinator())
  }

  var body: some Scene {
    WindowGroup {
      RootView(coordinator: coordinator, screens: ScreenFactory(services: services, navigation: coordinator))
    }
  }
}

/// Which services the app runs on, from how it was launched.
enum ServiceChoice: Equatable {
  case live
  case sample(offline: Bool, noStorage: Bool = false)

  /// Set by XCTest in the app that hosts the unit tests.
  static let unitTestHostVariable = "XCTestConfigurationFilePath"

  init(arguments: [String], environment: [String: String]) {
    if arguments.contains(LaunchArgument.sampleServices) || environment[Self.unitTestHostVariable] != nil {
      self = .sample(
        offline: arguments.contains(LaunchArgument.sampleOffline),
        noStorage: arguments.contains(LaunchArgument.sampleNoStorage)
      )
    } else {
      self = .live
    }
  }
}
