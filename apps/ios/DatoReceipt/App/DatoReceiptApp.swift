import SwiftUI

@main
struct DatoReceiptApp: App {
  private let provider: any ReceiptDataProvider = SampleReceiptDataProvider(
    connectivity: ProcessInfo.processInfo.arguments.contains(LaunchArgument.sampleOffline) ? .offline : .online
  )

  var body: some Scene {
    WindowGroup {
      RootView(provider: provider)
    }
  }
}
