import Foundation
import Observation

struct ReadingStepRow: Sendable, Identifiable {
  let id: ReadingStepKind
  let title: LocalizedStringResource
  let state: ReadingStepState
}

@MainActor
@Observable
final class ReadingViewModel {
  private(set) var steps: [ReadingStepRow] = []
  private(set) var receiptId: String?

  private let provider: any ReceiptDataProvider

  init(provider: any ReceiptDataProvider) {
    self.provider = provider
  }

  func load() async {
    let progress = await provider.readingProgress()
    receiptId = progress.receiptId
    steps = progress.steps.map { step in
      ReadingStepRow(id: step.kind, title: Self.title(for: step.kind), state: step.state)
    }
  }

  private static func title(for kind: ReadingStepKind) -> LocalizedStringResource {
    switch kind {
    case .scanComplete(let lengthCentimeters):
      LocalizedStringResource("reading.step.scanComplete \(lengthCentimeters)")
    case .textRecognized:
      LocalizedStringResource("reading.step.textRecognized")
    case .itemsAndVat:
      LocalizedStringResource("reading.step.itemsAndVat")
    case .merchantFromRegister:
      LocalizedStringResource("reading.step.merchantFromRegister")
    }
  }
}

extension ReadingStepState {
  var label: LocalizedStringResource {
    switch self {
    case .done:
      LocalizedStringResource("reading.stepState.done")
    case .inProgress:
      LocalizedStringResource("reading.stepState.inProgress")
    case .waiting:
      LocalizedStringResource("reading.stepState.waiting")
    }
  }
}
