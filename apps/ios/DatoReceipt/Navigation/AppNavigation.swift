import Foundation

/// How view models move between screens. `AppCoordinator` implements it for
/// the app; tests record the calls.
@MainActor
protocol AppNavigation: AnyObject {
  /// Opens `route` on top of the current screen.
  func show(_ route: Route)
  /// Swaps the current screen for `route`, so going back skips it.
  func replaceCurrent(with route: Route)
  /// Opens `route` directly above the receipts list.
  func startOver(with route: Route)
  func goBack()
  func backToReceipts()
}
