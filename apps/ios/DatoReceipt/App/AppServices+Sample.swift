import Foundation

extension AppServices {
  /// The sample services this build runs on: no real scanner, camera, PDF or
  /// OneDrive yet. `offline` makes every upload wait, as without signal.
  static func sample(offline: Bool, appVersion: String) -> AppServices {
    let scanner = SampleScanner()
    let fileNaming = ReceiptFileNameBuilder()
    let remoteStore = SampleRemoteStore(connectivity: offline ? .offline : .online)
    let store = SampleReceiptStore(receipts: SampleReceipts.make(now: Date(), fileNaming: fileNaming))
    let library = ReceiptLibrary(
      store: store,
      pdfComposer: SamplePDFComposer(),
      remoteStore: remoteStore,
      fileNaming: fileNaming
    )
    return AppServices(
      scanner: scanner,
      samplePaper: scanner,
      camera: SampleCamera(),
      remoteStore: remoteStore,
      fileNaming: fileNaming,
      library: library,
      dateFormatter: ReceiptDateFormatter(),
      appVersion: appVersion
    )
  }
}
