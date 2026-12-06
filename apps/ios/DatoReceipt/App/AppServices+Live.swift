import Foundation

extension AppServices {
  /// The services of the real app: the VisionKit camera, PDFs and history in
  /// Application Support, OneDrive through a folder chosen in Files. The
  /// scanner is not supported yet ("Připravujeme").
  static func live(appVersion: String) -> AppServices {
    let fileNaming = ReceiptFileNameBuilder()
    let remoteStore = FolderRemoteStore()
    let library = ReceiptLibrary(
      store: historyStore(),
      pdfComposer: ImagePDFComposer(),
      remoteStore: remoteStore,
      fileNaming: fileNaming
    )
    return AppServices(
      scanner: ComingSoonScanner(),
      samplePaper: nil,
      camera: DocumentCamera(),
      remoteStore: remoteStore,
      fileNaming: fileNaming,
      library: library,
      dateFormatter: ReceiptDateFormatter(),
      appVersion: appVersion
    )
  }

  /// The history in Application Support. Should that folder be unusable, the
  /// history lives in the temporary folder for this session rather than not at all.
  private static func historyStore() -> any ReceiptStore {
    if let folder = try? FileReceiptStore.applicationSupportFolder(), let store = try? FileReceiptStore(folder: folder) {
      return store
    }
    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("Receipts", isDirectory: true)
    if let store = try? FileReceiptStore(folder: temporary) {
      return store
    }
    return SampleReceiptStore(receipts: [])
  }
}
