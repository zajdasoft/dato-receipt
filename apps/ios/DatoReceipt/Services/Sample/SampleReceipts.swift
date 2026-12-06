import Foundation

/// The three receipts of the design's history, dated relative to `now`, in the sample OneDrive.
enum SampleReceipts {
  static func make(now: Date, calendar: Calendar = .current, fileNaming: any FileNaming) -> [Receipt] {
    let startOfToday = calendar.startOfDay(for: now)
    func date(daysAgo: Int, hour: Int, minute: Int) -> Date {
      let day = calendar.date(byAdding: .day, value: -daysAgo, to: startOfToday) ?? startOfToday
      return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }
    return [
      receipt("Lana a karabiny na zakázku Novák", createdAt: date(daysAgo: 0, hour: 18, minute: 21), .uploading, fileNaming),
      receipt("Tankování, cesta do Brna", createdAt: date(daysAgo: 1, hour: 7, minute: 45), .uploaded, fileNaming),
      receipt("Kancelářské potřeby", createdAt: date(daysAgo: 4, hour: 17, minute: 2), .waitingForUpload, fileNaming),
    ]
  }

  private static func receipt(
    _ purchaseDescription: String,
    createdAt: Date,
    _ uploadState: UploadState,
    _ fileNaming: any FileNaming
  ) -> Receipt {
    let page = ScannedPage(id: UUID(), source: .scanner, capturedAt: createdAt, lengthInCentimetres: 33)
    let file = RemoteFile(
      folder: fileNaming.folder(for: createdAt, template: .standard),
      name: fileNaming.fileName(purchaseDescription: purchaseDescription, createdAt: createdAt, takenNames: []),
      providerId: .oneDrive
    )
    return Receipt(
      id: UUID(),
      purchaseDescription: purchaseDescription,
      createdAt: createdAt,
      page: page,
      remoteFile: file,
      uploadState: uploadState
    )
  }
}
