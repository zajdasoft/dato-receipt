import SwiftUI

/// Screen 2 · Skenování. Waits for paper; scanning starts on insert.
struct ScanScreen: View {
  let onCancel: () -> Void
  let onSimulateInsert: () -> Void

  var body: some View {
    FillingScrollView {
      VStack(spacing: 20) {
        BackLink(title: "scan.cancel", action: onCancel)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityIdentifier(AccessibilityIdentifier.Scan.cancel)

        Spacer(minLength: 0)

        VStack(spacing: 28) {
          ScannerInsertIllustration()
          VStack(spacing: 10) {
            Text("scan.title")
              .font(.title.weight(.bold))
              .accessibilityAddTraits(.isHeader)
            Text("scan.message")
              .font(.body)
              .foregroundStyle(Theme.secondaryText)
          }
          .multilineTextAlignment(.center)
          HStack(spacing: 10) {
            StatusDot()
            Text("scan.status.waitingForPaper")
              .font(.subheadline.weight(.medium))
          }
          .padding(.vertical, 10)
          .padding(.horizontal, 16)
          .background(Theme.surface, in: Capsule())
          .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
          .accessibilityElement(children: .combine)
        }

        Spacer(minLength: 0)

        Button(action: onSimulateInsert) {
          Text("scan.simulateInsert")
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityIdentifier(AccessibilityIdentifier.Scan.simulateInsert)

        Text("scan.footnote")
          .font(.footnote)
          .foregroundStyle(Theme.tertiaryText)
          .multilineTextAlignment(.center)
      }
      .padding(.top, 12)
      .padding(.horizontal, Theme.screenPadding)
      .padding(.bottom, 16)
    }
    .background(Theme.background)
    .foregroundStyle(Theme.ink)
    .toolbar(.hidden, for: .navigationBar)
  }
}

/// A receipt going into the scanner's slot.
private struct ScannerInsertIllustration: View {
  var body: some View {
    ZStack(alignment: .top) {
      RoundedRectangle(cornerRadius: 12)
        .fill(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.inputBorder, lineWidth: 2))
        .frame(width: 160, height: 50)
        .offset(y: 96)
      Capsule()
        .fill(Theme.ink)
        .frame(width: 120, height: 6)
        .offset(y: 96)
      RoundedRectangle(cornerRadius: 3)
        .fill(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.ink, lineWidth: 2))
        .overlay(alignment: .topLeading) {
          VStack(alignment: .leading, spacing: 9) {
            ForEach(Array([52, 40, 52, 30, 52].enumerated()), id: \.offset) { _, width in
              Capsule()
                .fill(Theme.mutedMark)
                .frame(width: CGFloat(width), height: 3)
            }
          }
          .padding(.top, 17)
          .padding(.leading, 12)
        }
        .frame(width: 76, height: 92)
        .offset(y: 14)
      Circle()
        .fill(Theme.readyDot)
        .frame(width: 10, height: 10)
        .offset(x: 60, y: 116)
    }
    .frame(width: 200, height: 170, alignment: .top)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("scan.illustration.accessibilityLabel"))
    .accessibilityAddTraits(.isImage)
  }
}
