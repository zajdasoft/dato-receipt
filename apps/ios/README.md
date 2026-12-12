# iOS app

The iOS app (SwiftUI): scan or photograph a receipt, check it is legible,
describe the purchase, save it as a PDF on the phone and in the storage the
user chooses. The screens are in `docs/ui/mobile/`. On the phone the app uses
the camera (VisionKit document scanner), scans with the DS-80W over its Wi-Fi
through the Rust bridge, keeps the history and PDFs in Application Support, and
stores each PDF with a storage provider: OneDrive (Microsoft Graph) or a folder
on the phone. The UI tests run on the sample services (`--sample-services`),
and so does the app that hosts the unit tests: no test reaches the network.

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
│   ├── App/                 composition root: DatoReceiptApp, AppServices (+Live, +Sample: which implementations
│   │                        run), OneDriveConfiguration+Live (the Entra app registration)
│   ├── Navigation/          Route, AppNavigation (protocol), AppCoordinator (the path), RootView, ScreenFactory
│   ├── Screens/<Name>/      one folder per screen: <Name>View (layout, binds) + <Name>ViewModel (logic)
│   │                        Receipts, Scan, Review, Describe, Done, Detail, Settings
│   ├── Screens/Shared/      date formatting, upload-state labels and badge, the storage choice
│   │                        (StorageChoiceViewModel + StorageChoiceList: Nastavení and the first save)
│   ├── Model/               Receipt, ScannedPage, RemoteFile, UploadState, Scanner, Storage — plain values
│   ├── Services/Protocols/  ScannerService, CameraCapture, ReceiptStore, PDFComposer, StorageProvider,
│   │                        FileNaming, HTTPTransport, TokenStore, WebSignIn
│   ├── Services/Library/    ReceiptLibrary: save, re-scan, correct, delete — the receipt rules over the services
│   ├── Services/FileNaming/ ReceiptFileNameBuilder: YYYY-MM-DD_HH-MM_<description>.pdf in the storage's
│   │                        FolderTemplate (Účtenky/{YYYY}/{MM} unless the user set another)
│   ├── Services/Storage/    FileReceiptStore: index.json + one PDF per receipt, atomic writes
│   ├── Services/StorageProviders/  StorageProviderRegistry (the providers, the chosen one),
│   │                        LocalFolderProvider ("Na mém iPhonu"), OneDrive/ (MicrosoftSignIn: PKCE,
│   │                        tokens, refresh; OneDriveProvider: Graph upload, status, delete)
│   ├── Services/Network/    URLSessionTransport, SystemNetworkInterfaces (getifaddrs)
│   ├── Services/Scanner/    NetworkScanner (the DS-80W: sessions, address, diagnostics) over
│   │                        ScannerLink; NetworkScannerDiscovery finds it without an address;
│   │                        BridgeScannerLink is the only file that sees the bridge
│   ├── Services/Sample/     sample implementations, wired only in App/
│   ├── Platform/            device implementations: DocumentCamera (VisionKit), ImagePDFComposer,
│   │                        KeychainTokenStore, WebAuthenticationSignIn (ASWebAuthenticationSession)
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
`DatoReceiptTests/Fakes`). A real scanner, camera, PDF composer or storage
provider is a new type conforming to the protocol (in `Platform/` when it needs a
device framework), swapped in `App/`.

## Storage providers

Receipts go to the storage provider the user chooses in Nastavení → Úložiště
(the first save asks). `StorageProvider` (`Services/Protocols/`) is the one
protocol: identity, capabilities, sign-in, and upload/status/delete on
`<folder>/<file>.pdf`, where the folder is the provider's template expanded
for the receipt's month (`Účtenky/{YYYY}/{MM}` by default; set per provider
in Nastavení → Úložiště, kept by `StorageProviderRegistry`; tokens in any
letter case; `FolderTemplate` refuses what OneDrive refuses in a folder name:
`: * ? " < > | \`, and a name ending in a space or a period). Screens and `ReceiptLibrary` decide by
capabilities only:

- `needsSignIn`: Přihlásit/Odhlásit in Nastavení; a save while signed out asks first.
- `confirmsStorage`: only then can a receipt show as stored, e.g. "Uloženo na
  OneDrive" (R1), and only once the provider confirmed this version of the
  file. The folder on the phone does not have it: it is not a copy off the
  phone. The app says nothing about the paper.
- `deletes`: Odstranit and a rename (store the new file, then delete the old
  one) reach the provider.

Each receipt remembers its provider id and the provider's reference (the
OneDrive item id) in `RemoteFile`, so a receipt stays with the provider it was
saved to after the user switches. The offline queue is the history: every
receipt not yet confirmed is asked about again while the list or Uloženo
shows, and uploaded again from the phone's PDF when its provider does not
have it, or may still hold an earlier version at the same path. Waiting for a
sign-in reads differently from waiting for a connection, and offers
Přihlásit. Odstranit takes the receipt off the phone at once; remote deletes
that cannot run yet wait in `remote-deletes.json` and run once they can.

A new provider (iCloud Drive, Google Drive, Dropbox, WebDAV) is a new type
conforming to `StorageProvider` that passes `StorageProviderContract`
(`DatoReceiptTests/Storage/`), built and added to the registry in
`App/AppServices+Live.swift`; nothing in the screens or `ReceiptLibrary` changes.

**OneDrive** signs in with the OAuth 2.0 authorization code flow and PKCE in
the system sign-in sheet (`ASWebAuthenticationSession`), as a public client of
the Entra app registration in `App/OneDriveConfiguration+Live.swift` (client
id, tenant, redirect `msauth.com.zajdasoft.dato.receipt://auth`; scopes
`offline_access Files.ReadWrite User.Read`). Tokens live in the keychain
(this device only); the access token is refreshed when it runs out and after
a 401. Switching the authority to work, school and personal accounts is the
one `tenant` value there (`common`), once the registration allows it. MSAL is
not used: no package to resolve in CI, no keychain-sharing entitlement, and
the whole flow runs against a fake Microsoft cloud in the tests.

**Na mém iPhonu** writes to the app's Documents folder, visible in Files under
On My iPhone › Účtenky (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`).

The Files folder picker of #9 is retired: OneDrive does not offer folder
picking to other apps, and iCloud Drive gets a native provider of its own.

## Build and test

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

## Finding the scanner

Without an address typed in Nastavení, `NetworkScannerDiscovery` looks for the
DS-80W on TCP 1865: the last address where a session opened, then
`192.168.223.1` (its own `DIRECT-…` Wi-Fi), then a sweep of the phone's
subnets — the Personal Hotspot (`bridge…`) first, then Wi-Fi (`en0`), then the
other interfaces, each capped at a /24 (cellular, VPN, loopback and link-local
left out). The ESC/I-2 session that follows confirms it; only then is the
address remembered. The receipts list and Nastavení check every 5 s while
they show: the known addresses each time, the subnets when the screen appears,
on Skenovat, and otherwise at most once a minute (`ScannerSearch`). Plain TCP connections: no entitlement is needed, only the
local network permission (`NSLocalNetworkUsageDescription`).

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
