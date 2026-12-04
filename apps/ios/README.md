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

Build and test on a Mac with Xcode 16 and XcodeGen:

```sh
cd apps/ios
xcodegen generate
xcodebuild test -project DatoReceipt.xcodeproj -scheme DatoReceipt \
  -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO \
  -skip-testing:DatoReceiptUITests/MainFlowUITests/testMainFlowCapturesEveryScreenInDarkMode
```

The dark-mode walk checks that every screen really is dark, so it runs alone
with the simulator switched to dark (`xcrun simctl ui booted appearance dark`)
and `-only-testing:` in place of `-skip-testing:`; `ios.yml` does both passes.

Without a Mac, `.github/workflows/ios.yml` does the same on every pull request
that touches `apps/ios` and uploads the screenshots as the `ios-screenshots`
artifact.

Shared logic will come from `crates/receipt-core` through UniFFI bindings.
Signing and TestFlight distribution need macOS and come with a later ticket.
