import XCTest

/// The folder rules of `apps/ios/README.md`: screens are a view and a view model,
/// only views know SwiftUI, and device frameworks stay in `Platform/` (acceptance 17).
final class ArchitectureTests: XCTestCase {
  private let appFiles = SourceTree.swiftFiles(in: "DatoReceipt")

  func testTheSourcesAreFound() {
    XCTAssertGreaterThan(appFiles.count, 30, "sources not found under \(SourceTree.root?.path ?? "nil")")
  }

  func testEveryScreenFolderHasAViewAndAViewModel() {
    let screenFolders = Set(
      appFiles
        .filter { $0.hasPrefix("Screens/") && !$0.hasPrefix("Screens/Shared/") }
        .map { $0.split(separator: "/")[1] }
    )
    XCTAssertEqual(screenFolders.count, 7, "\(screenFolders.sorted())")
    for screen in screenFolders {
      XCTAssertTrue(appFiles.contains("Screens/\(screen)/\(screen)View.swift"), "\(screen) has no view")
      XCTAssertTrue(appFiles.contains("Screens/\(screen)/\(screen)ViewModel.swift"), "\(screen) has no view model")
    }
  }

  func testViewModelsServicesModelAndNavigationStateDoNotKnowSwiftUI() throws {
    let logicFiles = appFiles.filter { file in
      file.hasSuffix("ViewModel.swift")
        || file.hasPrefix("Model/")
        || file.hasPrefix("Services/")
        || ["Navigation/Route.swift", "Navigation/AppNavigation.swift", "Navigation/AppCoordinator.swift"].contains(file)
    }
    XCTAssertGreaterThan(logicFiles.count, 20)
    for file in logicFiles {
      let source = try SourceTree.contents(of: file, in: "DatoReceipt")
      for module in ["SwiftUI", "UIKit", "DesignSystem", "VisionKit", "PDFKit"] {
        XCTAssertFalse(source.contains("import \(module)"), "\(file) imports \(module)")
      }
    }
  }

  func testOnlySampleCodeLivesUnderServicesSample() throws {
    for file in appFiles where file.hasPrefix("Services/Sample/") {
      XCTAssertTrue(file.hasPrefix("Services/Sample/Sample"), "\(file) is not named as a sample")
    }
    for file in appFiles where !file.hasPrefix("Services/Sample/") && !file.hasPrefix("App/") {
      let source = try SourceTree.contents(of: file, in: "DatoReceipt")
      for sample in ["SampleScanner(", "SampleCamera(", "SampleReceiptStore(", "SampleRemoteStore(", "SamplePDFComposer("] {
        XCTAssertFalse(source.contains(sample), "\(file) builds \(sample)…): sample services are wired only in App/")
      }
    }
  }
}
