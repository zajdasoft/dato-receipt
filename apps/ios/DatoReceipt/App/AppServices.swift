import Foundation

/// Every service the screens use, built once at launch. Swap an implementation
/// here (or in `AppServices+Sample.swift`) and no screen changes.
@MainActor
struct AppServices {
  let scanner: any ScannerService
  /// Set only while the scanner is a sample that the user feeds by hand.
  let samplePaper: (any SamplePaperFeeding)?
  let camera: any CameraCapture
  /// The storage providers on offer and the one chosen.
  let storage: StorageProviderRegistry
  let fileNaming: any FileNaming
  let library: ReceiptLibrary
  let dateFormatter: ReceiptDateFormatter
  let appVersion: String
}
