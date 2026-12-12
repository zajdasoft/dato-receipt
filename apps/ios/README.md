# iOS app

The iOS app (SwiftUI): scan or photograph a receipt, check it is legible,
describe the purchase, save it as a PDF on the phone and on OneDrive. The
screens are in `docs/ui/mobile/`. On the phone the app uses the camera
(VisionKit document scanner), keeps the history and PDFs in Application
Support, writes to a OneDrive folder the user picks in Files, and scans with
the DS-80W over its Wi-Fi through the Rust bridge. The UI tests run on the
sample services (`--sample-services`), and so does the app that hosts the unit
tests: no test reaches the network.

## Where things are

```
apps/ios/
├── project.yml              XcodeGen spec; the .xcodeproj is generated, never committed
├── scripts/                 build-scanner-ffi.sh: the scanner bridge, run before xcodegen (Mac, Rust)
├── ScannerBridge/           generated, never committed: ScannerFFI.xcframework (Rust, device +
│                            simulator) and Generated/ (UniFFI Swift bindings, C header, module map)
├── DesignSystem/            framework: look only, no app logic, a #Preview per file
│   ├── Tokens/              Palette (light + dark hex), Theme (colours), Typography, Layout (spacing, radii, sizes)
│   ├── Components/          buttons, back link, round icon button, card, list row, status badge,
│   │                        scanner-state chip, scan button, text area, ⋯ menu, zoomable preview, receipt paper
│   └── Illustrations/       scanner, saved tick
├── DatoReceipt/             the app
│   ├── App/                 composition root: DatoReceiptApp, AppServices (+Live, +Sample: which implementations run)
│   ├── Navigation/          Route, AppNavigation (protocol), AppCoordinator (the path), RootView, ScreenFactory
│   ├── Screens/<Name>/      one folder per screen: <Name>View (layout, binds) + <Name>ViewModel (logic)
│   │                        Receipts, Scan, Review, Describe, Done, Detail, Settings
│   ├── Screens/Shared/      date formatting, upload-state labels and badge, used by several screens
│   ├── Model/               Receipt, ScannedPage, RemoteFile, UploadState, Scanner — plain values
│   ├── Services/Protocols/  ScannerService, CameraCapture, ReceiptStore, PDFComposer, RemoteStore, FileNaming
│   ├── Services/Library/    ReceiptLibrary: save, re-scan, correct, delete — the receipt rules over the services
│   ├── Services/FileNaming/ ReceiptFileNameBuilder: YYYY-MM-DD_HH-MM_<description>.pdf in Účtenky/<year>/<month>
│   ├── Services/Storage/    FileReceiptStore: index.json + one PDF per receipt, atomic writes
│   ├── Services/Scanner/    NetworkScanner (the DS-80W: sessions, address, diagnostics) over
│   │                        ScannerLink; BridgeScannerLink is the only file that sees the bridge
│   ├── Services/Sample/     sample implementations, wired only in App/
│   ├── Platform/            device implementations: DocumentCamera (VisionKit), ImagePDFComposer,
│   │                        FolderRemoteStore (OneDrive via a Files folder, security-scoped bookmark)
│   └── Resources/           Localizable.xcstrings (every user-facing string, en + cs), app icon
├── DatoReceiptTests/        unit tests: view models and services against Fakes/, theme contrast, folder rules
├── DatoReceiptUITests/      the seven screens clicked through, screenshots in light and dark
└── Shared/                  accessibility identifiers compiled into the app and the UI tests
```

Rules the tests hold (`DatoReceiptTests/Support/ArchitectureTests.swift`,
`DatoReceiptTests/DesignSystem/ThemeUsageTests.swift`):

- Every `Screens/<Name>/` has `<Name>View.swift` and `<Name>ViewModel.swift`.
- View models, `Model/`, `Services/` and the navigation state import neither
  SwiftUI, UIKit, VisionKit, PDFKit nor `DesignSystem`; they are unit-tested
  without a screen. Device frameworks are used only in `Platform/` and views.
- Sample services are built only in `App/`.
- No literal colour outside `DesignSystem/Tokens/PaletteColor.swift`; every colour
  has a dark variant.

To change what a screen shows, edit its view; what it does, its view model;
how something is stored or talked to, a service (and its fake in
`DatoReceiptTests/Fakes`). A real scanner, camera, PDF composer or OneDrive
client is a new type conforming to the protocol (in `Platform/` when it needs a
device framework), swapped in `App/`.

Build and test on a Mac with Xcode 26, XcodeGen and Rust (rustup; App Store
Connect accepts only builds made with the iOS 26 SDK or later; the deployment
target stays iOS 17):

```sh
cd apps/ios
scripts/build-scanner-ffi.sh
xcodegen generate
xcodebuild test -project DatoReceipt.xcodeproj -scheme DatoReceipt \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO \
  -skip-testing:DatoReceiptUITests/ScreenWalkUITests/testEveryScreenInDarkAppearance
```

The dark-mode walk checks that every screen really is dark, so it runs alone
with the simulator switched to dark (`xcrun simctl ui booted appearance dark`)
and `-only-testing:` in place of `-skip-testing:`; `ios.yml` does both passes.

Without a Mac, `.github/workflows/ios.yml` does the same on every pull request
that touches `apps/ios`, `crates/` or the Cargo manifest, and uploads the
screenshots as the `ios-screenshots` artifact.

## Scanner diagnostics

Every scan session is recorded (protocol bytes in hex, image data left out,
outcome and technical cause in a header) into
`Caches/ScannerDiagnostics/scanner-diagnostics.txt`, newest session first, up
to about 2 MB. Nastavení → Diagnostika skeneru shares it through the share
sheet.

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

It runs on manual dispatch (once the workflow is on `main`) and on every push
to a `testflight/**` branch, creating one at an existing commit included (there
is no paths filter: these branches exist only to ship builds); never on pull
requests. It needs:

- `DEVELOPMENT_TEAM` in `project.yml` set to the Team ID (while it reads
  `TEAMID_PENDING` the run ends after the preflight job and uploads nothing);
- repository secrets `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`
  and `APP_STORE_CONNECT_KEY` (the `.p8` file content, or its base64) of a key
  with the Admin role;
- an App ID `com.zajdasoft.dato.receipt` and its app record in App Store Connect.

After the run, App Store Connect processes the build for a few minutes before
it shows in TestFlight; internal testers then install it from the TestFlight app.
