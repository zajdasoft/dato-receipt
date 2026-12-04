import XCTest

final class AppIdentityTests: XCTestCase {
  func testTheAppCarriesTheBundleIdRegisteredWithApple() {
    XCTAssertEqual(Bundle.main.bundleIdentifier, "com.zajdasoft.dato.receipt")
  }

  func testTheAppDeclaresItUsesNoNonExemptEncryption() {
    let declared = Bundle.main.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool

    XCTAssertEqual(declared, false)
  }

  func testTheGeneratedInfoPlistKeysSurviveTheMerge() {
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIUserInterfaceStyle") as? String, "Light")
    XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen"))
  }
}
