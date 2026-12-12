import SwiftUI

/// A multi-line text input on a card with a placeholder.
public struct TextArea: View {
  @Binding private var text: String
  private let placeholder: Text

  public init(text: Binding<String>, placeholder: Text) {
    _text = text
    self.placeholder = placeholder
  }

  public var body: some View {
    TextEditor(text: $text)
      .font(Typography.body)
      .foregroundStyle(Theme.ink)
      .scrollContentBackground(.hidden)
      .padding(Spacing.small)
      .frame(minHeight: Size.textAreaHeight)
      .background(alignment: .topLeading) {
        if text.isEmpty {
          placeholder
            .font(Typography.body)
            .foregroundStyle(Theme.tertiaryText)
            .padding(.vertical, Spacing.small + 8)
            .padding(.horizontal, Spacing.small + 5)
            .accessibilityHidden(true)
        }
      }
      .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.textArea))
      .overlay(RoundedRectangle(cornerRadius: Radius.textArea).stroke(Theme.inputBorder, lineWidth: Size.borderWidth))
  }
}

private struct TextAreaPreview: View {
  @State private var text = ""

  var body: some View {
    TextArea(text: $text, placeholder: Text(verbatim: "Např. lana a karabiny na zakázku Novák"))
      .padding(Spacing.screenEdge)
      .background(Theme.background)
  }
}

#Preview("Text area") {
  TextAreaPreview()
}
