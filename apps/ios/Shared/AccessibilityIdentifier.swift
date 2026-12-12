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
    static let needsStorage = "describe.needsStorage"
    static let saving = "describe.saving"
  }

  enum Done {
    static let title = "done.title"
    static let message = "done.message"
    static let scanAnother = "done.scanAnother"
    static let location = "done.location"
    static let backToReceipts = "done.backToReceipts"
    static let signIn = "done.signIn"
  }

  enum Detail {
    static let back = "detail.back"
    static let title = "detail.title"
    static let moreActions = "detail.moreActions"
    static let location = "detail.location"
    static let deleteFailed = "detail.deleteFailed"
    static let signIn = "detail.signIn"
  }

  enum Settings {
    static let back = "settings.back"
    static let version = "settings.version"
    static let scannerAddress = "settings.scannerAddress"
    static let folderTemplate = "settings.folderTemplate"
    static let folderTemplateProblem = "settings.folderTemplateProblem"
    static let shareDiagnostics = "settings.shareDiagnostics"
  }

  /// Úložiště in Nastavení and the first-save question; per provider by its id.
  enum Storage {
    static let location = "storage.location"
    static let signInProblem = "storage.signInProblem"

    static func choose(_ providerId: String) -> String {
      "storage.choose." + providerId
    }

    static func signIn(_ providerId: String) -> String {
      "storage.signIn." + providerId
    }

    static func signOut(_ providerId: String) -> String {
      "storage.signOut." + providerId
    }

    static func inUse(_ providerId: String) -> String {
      "storage.inUse." + providerId
    }
  }
}

/// The ids of the sample storage providers, for the UI tests to find their rows.
enum SampleStorageIdentifier {
  static let oneDrive = "onedrive"
  static let onThisPhone = "local"
}

/// Launch arguments the UI tests use to pick the sample services and their variants.
enum LaunchArgument {
  /// Run on the sample services instead of the camera, the phone's storage and OneDrive.
  static let sampleServices = "--sample-services"
  /// The sample OneDrive has no connection: uploads wait.
  static let sampleOffline = "--sample-offline"
  /// No storage provider chosen yet and the sample OneDrive signed out: the first save asks.
  static let sampleNoStorage = "--sample-no-storage"
}
