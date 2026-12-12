import Foundation
@testable import DatoReceipt

@MainActor
final class RecordingNavigation: AppNavigation {
  enum Call: Equatable {
    case show(Route)
    case replaceCurrent(Route)
    case startOver(Route)
    case goBack
    case backToReceipts
  }

  private(set) var calls: [Call] = []

  func show(_ route: Route) {
    calls.append(.show(route))
  }

  func replaceCurrent(with route: Route) {
    calls.append(.replaceCurrent(route))
  }

  func startOver(with route: Route) {
    calls.append(.startOver(route))
  }

  func goBack() {
    calls.append(.goBack)
  }

  func backToReceipts() {
    calls.append(.backToReceipts)
  }
}
