import Foundation
import Observation

/// The one place that decides which screen shows: a stack of routes above the
/// receipts list, bound to the `NavigationStack` in `RootView`.
@MainActor
@Observable
final class AppCoordinator: AppNavigation {
  var path: [Route] = []

  func show(_ route: Route) {
    path.append(route)
  }

  func replaceCurrent(with route: Route) {
    if path.isEmpty {
      path.append(route)
    } else {
      path[path.count - 1] = route
    }
  }

  func startOver(with route: Route) {
    path = [route]
  }

  func goBack() {
    if !path.isEmpty {
      path.removeLast()
    }
  }

  func backToReceipts() {
    path.removeAll()
  }
}
