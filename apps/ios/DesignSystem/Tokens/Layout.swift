import CoreGraphics

/// Gaps between elements, in points.
public enum Spacing {
  public static let hairline: CGFloat = 3
  public static let tight: CGFloat = 6
  public static let small: CGFloat = 10
  public static let medium: CGFloat = 14
  public static let large: CGFloat = 18
  public static let extraLarge: CGFloat = 22
  public static let section: CGFloat = 26
  /// Left and right margin of every screen.
  public static let screenEdge: CGFloat = 20
  /// Space under the status bar before a screen's first element.
  public static let screenTop: CGFloat = 8
  /// Space above the home indicator after a screen's last element.
  public static let screenBottom: CGFloat = 16
}

/// Corner radii.
public enum Radius {
  public static let thumbnail: CGFloat = 3
  public static let badge: CGFloat = 10
  public static let textArea: CGFloat = 14
  public static let button: CGFloat = 16
  public static let card: CGFloat = 16
  public static let scanButton: CGFloat = 20
}

/// Fixed sizes.
public enum Size {
  /// The smallest tap target, per Apple's Human Interface Guidelines.
  public static let minimumTapTarget: CGFloat = 44
  public static let primaryButtonHeight: CGFloat = 54
  public static let secondaryButtonHeight: CGFloat = 52
  public static let scanButtonHeight: CGFloat = 96
  public static let statusDot: CGFloat = 9
  public static let thumbnailWidth: CGFloat = 34
  public static let thumbnailHeight: CGFloat = 48
  public static let textAreaHeight: CGFloat = 160
  public static let borderWidth: CGFloat = 1
}
