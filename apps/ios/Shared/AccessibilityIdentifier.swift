/// Accessibility identifiers shared by the app and its UI tests. They are not user-facing.
enum AccessibilityIdentifier {
  enum Receipts {
    static let scannerChip = "receipts.scannerChip"
    static let scanWithScanner = "receipts.scanWithScanner"
    static let takePhoto = "receipts.takePhoto"
    static let rowPrefix = "receipts.row."

    static func row(receiptId: String) -> String {
      rowPrefix + receiptId
    }
  }

  enum Scan {
    static let cancel = "scan.cancel"
    static let simulateInsert = "scan.simulateInsert"
  }

  enum Reading {
    static let back = "reading.back"
    static let toReview = "reading.toReview"
    static let scanAnother = "reading.scanAnother"
  }

  enum Verification {
    static let later = "verification.later"
    static let fullScan = "verification.fullScan"
    static let doubtfulFieldPrefix = "verification.doubtfulField."
    static let confirm = "verification.confirm"
    static let remainingHint = "verification.remainingHint"

    static func doubtfulField(lineItemId: Int) -> String {
      doubtfulFieldPrefix + String(lineItemId)
    }
  }

  enum Saved {
    static let title = "saved.title"
    static let message = "saved.message"
    static let scanAnother = "saved.scanAnother"
    static let backToReceipts = "saved.backToReceipts"
  }

  enum Scanner {
    static let back = "scanner.back"
    static let networkName = "scanner.networkName"
    static let password = "scanner.password"
    static let connect = "scanner.connect"
  }
}

/// Launch arguments the UI tests use to pick a sample-data variant.
enum LaunchArgument {
  static let sampleOffline = "--sample-offline"
}
