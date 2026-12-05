import DesignSystem
import SwiftUI

/// The navigation stack: the receipts list at the bottom, `coordinator.path` above it.
struct RootView: View {
  @Bindable var coordinator: AppCoordinator
  let screens: ScreenFactory

  var body: some View {
    NavigationStack(path: $coordinator.path) {
      screens.receipts()
        .navigationDestination(for: Route.self) { route in
          screens.screen(for: route)
        }
    }
    .tint(Theme.accentText)
  }
}
