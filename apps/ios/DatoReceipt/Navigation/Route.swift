import Foundation

/// Every screen above the receipts list, with what it needs to show.
enum Route: Hashable {
  case scan(CaptureTarget)
  case review(ScannedPage, CaptureTarget)
  case describe(DescribeRequest)
  case done(SavedReceipt)
  case detail(Receipt.ID)
  case settings
}

/// What a capture is for.
enum CaptureTarget: Hashable, Sendable {
  case newReceipt
  /// A new scan of a saved receipt.
  case replacement(of: Receipt.ID)
}

/// What the description screen saves.
enum DescribeRequest: Hashable, Sendable {
  case newReceipt(ScannedPage)
  case replacement(of: Receipt.ID, page: ScannedPage)
  /// A corrected description of a saved receipt.
  case correction(of: Receipt.ID)
}
