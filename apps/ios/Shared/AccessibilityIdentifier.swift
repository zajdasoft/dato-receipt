/// Accessibility identifiers shared by the app and its UI tests. They are not user-facing.
enum AccessibilityIdentifier {
  enum Receipts {
    static let settings = "receipts.settings"
    static let scan = "receipts.scan"
    static let takePhoto = "receipts.takePhoto"
    static let photoFailed = "receipts.photoFailed"
    static let rowPrefix = "receipts.row."

    static func row(receiptId: String) -> String {
      rowPrefix + receiptId
    }
  }

  enum Scan {
    static let cancel = "scan.cancel"
    static let sampleInsert = "scan.sampleInsert"
    static let scanFailed = "scan.scanFailed"
    static let state = "scan.state"
    static let retry = "scan.retry"
  }

  enum Review {
    static let discard = "review.discard"
    static let preview = "review.preview"
    static let accept = "review.accept"
    static let retake = "review.retake"
  }

  enum Describe {
    static let back = "describe.back"
    static let text = "describe.text"
    static let save = "describe.save"
    static let saveHint = "describe.saveHint"
    static let saveFailed = "describe.saveFailed"
    static let needsFolder = "describe.needsFolder"
  }

  enum Done {
    static let title = "done.title"
    static let message = "done.message"
    static let scanAnother = "done.scanAnother"
    static let backToReceipts = "done.backToReceipts"
  }

  enum Detail {
    static let back = "detail.back"
    static let title = "detail.title"
    static let moreActions = "detail.moreActions"
    static let deleteFailed = "detail.deleteFailed"
  }

  enum Settings {
    static let back = "settings.back"
    static let version = "settings.version"
    static let chooseFolder = "settings.chooseFolder"
    static let scannerAddress = "settings.scannerAddress"
    static let shareDiagnostics = "settings.shareDiagnostics"
  }
}

/// Launch arguments the UI tests use to pick the sample services and their variants.
enum LaunchArgument {
  /// Run on the sample services instead of the camera, the phone's storage and OneDrive.
  static let sampleServices = "--sample-services"
  /// The sample OneDrive has no connection: uploads wait.
  static let sampleOffline = "--sample-offline"
}
