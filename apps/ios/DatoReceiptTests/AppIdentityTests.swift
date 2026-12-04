import XCTest

final class AppIdentityTests: XCTestCase {
  func testTheAppCarriesTheBundleIdRegisteredWithApple() {
    XCTAssertEqual(Bundle.main.bundleIdentifier, "com.zajdasoft.dato.receipt")
  }

  func testTheAppDeclaresItUsesNoNonExemptEncryption() {
    let declared = Bundle.main.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool

    XCTAssertEqual(declared, false)
  }

  func testTheAppIsIPhoneOnlyInPortrait() {
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIDeviceFamily") as? [Int], [1])
    XCTAssertEqual(
      Bundle.main.object(forInfoDictionaryKey: "UISupportedInterfaceOrientations") as? [String],
      ["UIInterfaceOrientationPortrait"]
    )
  }

  func testTheAppCarriesTheAppIcon() {
    let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
    let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]

    XCTAssertEqual(primary?["CFBundleIconName"] as? String, "AppIcon")
    XCTAssertNotNil(Bundle.main.url(forResource: "Assets", withExtension: "car"))
  }

  func testTheGeneratedInfoPlistKeysSurviveTheMerge() {
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIUserInterfaceStyle") as? String, "Light")
    XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen"))
  }
}
