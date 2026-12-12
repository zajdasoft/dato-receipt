import Foundation

extension AppServices {
  /// The services of the real app: the DS-80W over its Wi-Fi, the VisionKit
  /// camera, PDFs and history in Application Support, and the storage
  /// providers the user chooses from: OneDrive (Microsoft Graph) and a folder
  /// on the phone.
  static func live(appVersion: String) -> AppServices {
    let fileNaming = ReceiptFileNameBuilder()
    let storage = storageProviders()
    let library = ReceiptLibrary(
      store: historyStore(),
      pdfComposer: ImagePDFComposer(),
      storage: storage,
      fileNaming: fileNaming
    )
    return AppServices(
      scanner: scanner(appVersion: appVersion),
      samplePaper: nil,
      camera: DocumentCamera(),
      storage: storage,
      fileNaming: fileNaming,
      library: library,
      dateFormatter: ReceiptDateFormatter(),
      appVersion: appVersion
    )
  }

  /// OneDrive first, then the folder on the phone; the choice is remembered in user defaults.
  /// A new provider is built and added here, and nowhere else.
  private static func storageProviders() -> StorageProviderRegistry {
    let transport = URLSessionTransport()
    let microsoft = MicrosoftSignIn(
      configuration: .live,
      transport: transport,
      tokenStore: KeychainTokenStore(service: "com.zajdasoft.dato.receipt.onedrive"),
      webSignIn: WebAuthenticationSignIn()
    )
    return StorageProviderRegistry(
      providers: [
        OneDriveProvider(signIn: microsoft, transport: transport),
        LocalFolderProvider(root: LocalFolderProvider.documentsFolder()),
      ],
      defaults: .standard
    )
  }

  /// The DS-80W through the Rust protocol, found on the phone's networks; its diagnostics live in Caches,
  /// scanned images in the temporary folder like the camera's.
  private static func scanner(appVersion: String) -> NetworkScanner {
    let fileManager = FileManager.default
    let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
    let link = BridgeScannerLink()
    return NetworkScanner(
      link: link,
      discovery: NetworkScannerDiscovery(link: link, interfaces: SystemNetworkInterfaces()),
      settings: .standard,
      diagnosticsFolder: caches.appendingPathComponent("ScannerDiagnostics", isDirectory: true),
      capturesFolder: fileManager.temporaryDirectory.appendingPathComponent("Captures", isDirectory: true),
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
