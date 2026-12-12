import Foundation

extension AppServices {
  /// The sample services the UI tests run on: no real scanner, camera, PDF or
  /// storage. `offline` makes every OneDrive upload wait, as without signal;
  /// `noStorage` starts with no provider chosen and OneDrive signed out, so
  /// the first save asks where receipts go.
  static func sample(offline: Bool, noStorage: Bool, appVersion: String) -> AppServices {
    let scanner = SampleScanner()
    let fileNaming = ReceiptFileNameBuilder()
    let storage = StorageProviderRegistry(
      providers: [
        SampleStorageProvider.oneDrive(signedIn: !noStorage, connectivity: offline ? .offline : .online),
        SampleStorageProvider.onThisPhone(),
      ],
      defaults: nil,
      initial: noStorage ? nil : .oneDrive
    )
    let store = SampleReceiptStore(receipts: SampleReceipts.make(now: Date(), fileNaming: fileNaming))
    let library = ReceiptLibrary(
      store: store,
      pdfComposer: SamplePDFComposer(),
      storage: storage,
      fileNaming: fileNaming
    )
    return AppServices(
      scanner: scanner,
      samplePaper: scanner,
      camera: SampleCamera(),
      storage: storage,
      fileNaming: fileNaming,
      library: library,
      dateFormatter: ReceiptDateFormatter(),
      appVersion: appVersion
    )
  }
}
