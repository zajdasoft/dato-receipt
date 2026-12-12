import SwiftUI
import UIKit

/// Captured images one under another, for use inside `ZoomablePreview`. The
/// images are read from their files when the view appears.
public struct CapturedPages: View {
  private let imageFiles: [URL]
  @State private var images: [UIImage] = []

  public init(imageFiles: [URL]) {
    self.imageFiles = imageFiles
  }

  public var body: some View {
    VStack(spacing: Spacing.small) {
      ForEach(Array(images.enumerated()), id: \.offset) { _, image in
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .shadow(radius: 1.5, y: 1)
      }
    }
    .task(id: imageFiles) {
      images = imageFiles.compactMap { UIImage(contentsOfFile: $0.path) }
    }
  }
}
