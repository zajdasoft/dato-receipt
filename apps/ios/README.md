# iOS app

The iOS app (SwiftUI): scan, verify, ISDOC — the first piece of mobile Dato.
So far the six designed screens (`docs/ui/mobile/`) over sample data; no
scanner, camera, extraction or storage yet.

- `project.yml` — XcodeGen spec; the `.xcodeproj` is generated, never committed.
- `DatoReceipt/` — the app: `Model`, `Data` (the `ReceiptDataProvider` seam and
  its sample implementation), `ViewModels`, `Views`, `Resources`
  (`Localizable.xcstrings`: every user-facing string, Czech translations).
- `DatoReceiptTests/` — unit tests against fakes of `ReceiptDataProvider`.
- `DatoReceiptUITests/` — the clicked-through flow, one screenshot per screen.
- `Shared/` — accessibility identifiers compiled into the app and the UI tests.

Build and test on a Mac with Xcode 26 and XcodeGen (App Store Connect accepts
only builds made with the iOS 26 SDK or later; the deployment target stays
iOS 17):

```sh
cd apps/ios
xcodegen generate
xcodebuild test -project DatoReceipt.xcodeproj -scheme DatoReceipt \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO \
  -skip-testing:DatoReceiptUITests/MainFlowUITests/testMainFlowCapturesEveryScreenInDarkMode
```

The dark-mode walk checks that every screen really is dark, so it runs alone
with the simulator switched to dark (`xcrun simctl ui booted appearance dark`)
and `-only-testing:` in place of `-skip-testing:`; `ios.yml` does both passes.

Without a Mac, `.github/workflows/ios.yml` does the same on every pull request
that touches `apps/ios` and uploads the screenshots as the `ios-screenshots`
artifact.

Shared logic will come from `crates/receipt-core` through UniFFI bindings.

## TestFlight

The bundle id is `com.zajdasoft.dato.receipt`. `.github/workflows/testflight.yml`
archives the app for a generic iOS device, signs it automatically with the App
Store Connect API key (cloud-managed certificates, no certificate or profile in
the repository) and uploads it to TestFlight for internal testers. The build
number is the workflow's run number; `MARKETING_VERSION` in `project.yml` is the
version. `DatoReceipt/Info.plist` holds only what the generated Info.plist
cannot: `ITSAppUsesNonExemptEncryption = NO`, so TestFlight does not ask about
export compliance for every build. The app icon is a placeholder
(`DatoReceipt/Resources/Assets.xcassets/AppIcon.appiconset`, one 1024 px image
without alpha) until the final one is designed.

It runs on manual dispatch and on a push to `feat/11-testflight` or a
`testflight/**` branch that touches
`apps/ios` or the workflow, never on pull requests. It needs:

- `DEVELOPMENT_TEAM` in `project.yml` set to the Team ID (while it reads
  `TEAMID_PENDING` the run ends after the preflight job and uploads nothing);
- repository secrets `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`
  and `APP_STORE_CONNECT_KEY` (the `.p8` file content, or its base64) of a key
  with the Admin role;
- an App ID `com.zajdasoft.dato.receipt` and its app record in App Store Connect.

After the run, App Store Connect processes the build for a few minutes before
it shows in TestFlight; internal testers then install it from the TestFlight app.
