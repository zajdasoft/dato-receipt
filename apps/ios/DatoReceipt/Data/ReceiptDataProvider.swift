/// The source of everything the screens show. Sample data for now; the scanner,
/// extraction and store sit behind this protocol once they exist.
protocol ReceiptDataProvider: Sendable {
  func receiptSummaries() async -> [ReceiptSummary]
  func scannerInfo() async -> ScannerInfo
  func readingProgress() async -> ReadingProgress
  func receiptDetail(id: String) async -> ReceiptDetail?
  func confirmReceipt(_ request: ReceiptConfirmationRequest) async -> SaveOutcome
  func currentNetworkName() async -> String?
  func joinNetwork(name: String, password: String) async
}
