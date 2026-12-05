import SwiftUI

/// The composition root: builds the services and the navigation once.
@main
struct DatoReceiptApp: App {
  @State private var coordinator: AppCoordinator
  private let services: AppServices

  init() {
    let arguments = ProcessInfo.processInfo.arguments
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    services = AppServices.sample(offline: arguments.contains(LaunchArgument.sampleOffline), appVersion: version)
    _coordinator = State(initialValue: AppCoordinator())
  }

  var body: some Scene {
    WindowGroup {
      RootView(coordinator: coordinator, screens: ScreenFactory(services: services, navigation: coordinator))
    }
  }
}
