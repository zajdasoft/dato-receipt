import SwiftUI

/// Text styles of the design, on Dynamic Type so they grow with the user's text size.
/// The canvas sizes they stand for are noted per style.
public enum Typography {
  /// 30 pt bold: the title of the receipts screen and of the saved screen.
  public static let screenTitle: Font = .largeTitle.weight(.bold)
  /// 28 pt bold: the title of a step screen.
  public static let pageTitle: Font = .title.weight(.bold)
  /// 22 pt bold: a receipt's description on its detail.
  public static let detailTitle: Font = .title2.weight(.bold)
  /// 20 pt semibold: the scan button.
  public static let scanButtonTitle: Font = .title3.weight(.semibold)
  /// 17 pt semibold: a question above buttons, the primary button.
  public static let emphasizedBody: Font = .headline
  /// 17 pt: running text and text input.
  public static let body: Font = .body
  /// 16 pt semibold: list row titles, the secondary button.
  public static let rowTitle: Font = .callout.weight(.semibold)
  /// 16 pt medium: back links and menu items.
  public static let link: Font = .callout.weight(.medium)
  /// 16 pt: running text on the saved screen.
  public static let callout: Font = .callout
  /// 15 pt: hints under a title.
  public static let supporting: Font = .subheadline
  /// 15 pt medium: status chips.
  public static let chip: Font = .subheadline.weight(.medium)
  /// 14 pt: the scanner state inside the scan button, small metadata.
  public static let metadata: Font = .footnote
  /// 13 pt: row subtitles and footnotes.
  public static let caption: Font = .footnote
  /// 13 pt semibold, set in capitals: group headings.
  public static let sectionHeading: Font = .footnote.weight(.semibold)
  /// 12 pt semibold: status badges.
  public static let badge: Font = .caption.weight(.semibold)
}
