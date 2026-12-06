import SwiftUI

/// The composition root: builds the services and the navigation once. The UI
/// tests pass `--sample-services` to run on the sample services; the app on a
/// phone runs on the real ones.
@main
struct DatoReceiptApp: App {
  @State private var coordinator: AppCoordinator
  private let services: AppServices

  init() {
    let arguments = ProcessInfo.processInfo.arguments
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    if arguments.contains(LaunchArgument.sampleServices) {
      services = AppServices.sample(
        offline: arguments.contains(LaunchArgument.sampleOffline),
        noStorage: arguments.contains(LaunchArgument.sampleNoStorage),
        appVersion: version
      )
    } else {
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
