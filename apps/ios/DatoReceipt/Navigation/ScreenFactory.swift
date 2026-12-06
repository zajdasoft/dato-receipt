import SwiftUI

/// Builds each screen with its view model and the services it needs.
@MainActor
struct ScreenFactory {
  let services: AppServices
  let navigation: any AppNavigation

  func receipts() -> ReceiptsView {
    ReceiptsView(
      viewModel: ReceiptsViewModel(
        library: services.library,
        scanner: services.scanner,
        camera: services.camera,
        navigation: navigation,
        dateFormatter: services.dateFormatter
      )
    )
  }

  @ViewBuilder
  func screen(for route: Route) -> some View {
    switch route {
    case .scan(let target):
      ScanView(
        viewModel: ScanViewModel(
          target: target,
          scanner: services.scanner,
          samplePaper: services.samplePaper,
          navigation: navigation
        )
      )
    case .review(let page, let target):
      ReviewView(
        viewModel: ReviewViewModel(page: page, target: target, camera: services.camera, navigation: navigation)
      )
    case .describe(let request):
      DescribeView(
        viewModel: DescribeViewModel(
          request: request,
          library: services.library,
          storageChoice: storageChoice(),
          navigation: navigation
        )
      )
    case .done(let saved):
      DoneView(
        viewModel: DoneViewModel(
          saved: saved,
          library: services.library,
          scanner: services.scanner,
          camera: services.camera,
          navigation: navigation
        )
      )
    case .detail(let receiptId):
      DetailView(
        viewModel: DetailViewModel(
          receiptId: receiptId,
          library: services.library,
          scanner: services.scanner,
          camera: services.camera,
          navigation: navigation,
          dateFormatter: services.dateFormatter
        )
      )
    case .settings:
      SettingsView(
        viewModel: SettingsViewModel(
          scanner: services.scanner,
          storageChoice: storageChoice(),
          appVersion: services.appVersion,
          navigation: navigation
        )
      )
    }
  }

  private func storageChoice() -> StorageChoiceViewModel {
    StorageChoiceViewModel(storage: services.storage, fileNaming: services.fileNaming)
  }
}
