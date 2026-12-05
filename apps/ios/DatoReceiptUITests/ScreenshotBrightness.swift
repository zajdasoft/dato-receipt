import UIKit

/// Measures whether a screenshot shows the light or the dark palette.
enum ScreenshotBrightness {
  /// Brightness (0–1) of one pixel at the left edge, halfway down: always screen
  /// background, inside the 20 pt margin every screen keeps. `nil` when the
  /// pixel cannot be read, so a broken measurement never passes as dark.
  static func background(of image: UIImage) -> Double? {
    guard let cgImage = image.cgImage, cgImage.width > 4, cgImage.height > 0 else {
      return nil
    }
    let sampleX = 4
    let sampleY = cgImage.height / 2
    var pixel: [UInt8] = [0, 0, 0, 0]
    let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress,
          width: 1,
          height: 1,
          bitsPerComponent: 8,
          bytesPerRow: 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
      else {
        return false
      }
      context.draw(
        cgImage,
        in: CGRect(
          x: -CGFloat(sampleX),
          y: -CGFloat(cgImage.height - 1 - sampleY),
          width: CGFloat(cgImage.width),
          height: CGFloat(cgImage.height)
        )
      )
      return true
    }
    guard drawn, pixel[3] == 255 else {
      return nil
    }
    return (Double(pixel[0]) + Double(pixel[1]) + Double(pixel[2])) / (3 * 255)
  }
}
