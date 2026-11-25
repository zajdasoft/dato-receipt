import SwiftUI

enum Route: Hashable {
  case scan
  case reading
  case verification(receiptId: String)
  case saved(SavedReceipt)
  case scanner
}

struct RootView: View {
  let provider: any ReceiptDataProvider
  @State private var path: [Route] = []

  var body: some View {
    NavigationStack(path: $path) {
      ReceiptListScreen(
        viewModel: ReceiptListViewModel(provider: provider),
        onOpenScanner: { path.append(.scanner) },
        onScan: { path.append(.scan) },
        onOpenReceipt: { action in openReceipt(action) }
      )
      .navigationDestination(for: Route.self) { route in destination(for: route) }
    }
    .tint(Theme.accent)
    .preferredColorScheme(.light)
  }

  @ViewBuilder
  private func destination(for route: Route) -> some View {
    switch route {
    case .scan:
      ScanScreen(
        onCancel: { path.removeAll() },
        onSimulateInsert: { path.append(.reading) }
      )
    case .reading:
      ReadingScreen(
        viewModel: ReadingViewModel(provider: provider),
        onBack: { path.removeAll() },
        onReview: { receiptId in path.append(.verification(receiptId: receiptId)) },
        onScanAnother: { path = [.scan] }
      )
    case .verification(let receiptId):
      VerificationScreen(
        viewModel: VerificationViewModel(receiptId: receiptId, provider: provider),
        onLater: { path.removeAll() },
        onConfirmed: { saved in path = [.saved(saved)] }
      )
    case .saved(let saved):
      SavedScreen(
        viewModel: SavedViewModel(saved: saved),
        onScanAnother: { path = [.scan] },
        onBackToReceipts: { path.removeAll() }
      )
    case .scanner:
      ScannerScreen(
        viewModel: ScannerViewModel(provider: provider),
        onBack: { path.removeAll() }
      )
    }
  }

  private func openReceipt(_ action: ReceiptOpenAction) {
    switch action {
    case .reading:
      path.append(.reading)
    case .verification(let receiptId):
      path.append(.verification(receiptId: receiptId))
    }
  }
}
