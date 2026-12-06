# Handoff: iOS: storage providers as a strategy — OneDrive (Graph) and local folder first (#16)

**Branch:** `feat/16-storage-providers` (stacked on `feat/14-ios-scanner`; PR base is that branch)
**Issue:** #16 — https://github.com/zajdasoft/dato-receipt/issues/16
**Started:** 2026-12-06
**Status:** in-progress

## Scope (from issue body)

Receipts are saved to a **storage provider the user chooses** — a Strategy: one storage protocol, one implementation per provider, selected at runtime. The app is meant to become a free App Store download with its own user community (Zajdasoft's core built on useful freebies), so storage must not be tied to Zajdasoft's OneDrive tenant.

Reason now: the iOS Files folder picker cannot pick a OneDrive folder (OneDrive does not offer folder picking to other apps), so a direct OneDrive integration is needed for the operator's demo on 2026-12-07.

### The strategy
- **`StorageProvider` protocol** (replaces the single `RemoteStore`): identity (id, display name, icon), capabilities (needs sign-in, can confirm upload, can rename, can delete), session (sign in / sign out / current account), and operations on `Účtenky/<year>/<month>/<file>.pdf` (ensure folder, upload with a definite *stored* / *waiting* result, delete, rename = upload new + delete old after confirmed). Provider-specific types never leave the provider.
- **`StorageProviderRegistry`**: the list of available providers and the active one (persisted); the rest of the app talks only to the active provider through `ReceiptLibrary`.
- **Each receipt remembers its provider id and remote reference**, so switching providers later never loses track of where existing receipts live (re-upload/migration is a later ticket).
- R1 by capability: "Papír můžeš vyhodit" only when the active provider *confirmed* storage; a provider that cannot confirm always shows the honest waiting/kept-on-phone message.
- Nastavení: **Úložiště** section — choose the provider; per provider its account (Přihlásit / account + Odhlásit) or folder; the first save without a configured provider asks to choose one.

### Providers in this ticket
1. **OneDrive (Microsoft Graph)** — MSAL for iOS via SPM (or a justified PKCE flow), public client. Client ID `05d7942e-1458-4fca-8621-1b65fe80b9be`; authority **configurable**: tenant `e54ff749-ad04-453e-9727-638b538fef75` now, `common` (work, school and personal Microsoft accounts) once the app registration allows it — one configuration place. Redirect `msauth.com.zajdasoft.dato.receipt://auth`; scopes `Files.ReadWrite`, `User.Read`, `offline_access`; tokens in keychain, silent refresh; upload (session above 4 MB), delete, confirmed stored; offline queue with retry.
2. **Local folder on the phone** ("Na mém iPhonu" / app documents, visible in the Files app) — no sign-in, confirms immediately, the fallback that always works. The previous Files-folder-picker store is retired or reduced to this provider (decide and justify; folder picking can stay for iCloud Drive / local folders if it works there).

### Later tickets (not here)
iCloud Drive (native container), Google Drive, Dropbox, WebDAV/Nextcloud; migrating receipts between providers.

### Architecture
Providers behind the protocol, real ones built in `App/`, samples/fakes for UI tests; no MSAL/Graph types in view models; design system and MVVM unchanged.

### Acceptance
1. On the operator's iPhone: choose OneDrive, sign in once; a saved receipt appears at `Účtenky/<year>/<month>/<agreed name>.pdf` in OneDrive; Uloženo shows "Papír můžeš vyhodit" after Graph confirms.
2. Opravit popis renames on OneDrive (old file removed only after the new one is stored); Odstranit removes it.
3. Offline save waits and uploads by itself when online.
4. Choosing "Na mém iPhonu" saves locally and works without any account.
5. Odhlásit signs out and removes tokens from the keychain.
6. A new provider can be added by implementing the protocol and registering it — no changes to screens or `ReceiptLibrary` (shown by the contract tests).
7. No secrets in the repository; CI green.

## Notes from analysis

- **Deadline:** the operator demos the full flow tomorrow (2026-12-07). Order of work: the protocol + registry, then OneDrive (the demo needs it), then the local-folder provider, then Nastavení polish. Keep each step shippable.
- **Why a strategy:** the operator wants a free App Store app with a community; users bring their own storage. Design the protocol so iCloud Drive, Google Drive, Dropbox and WebDAV fit without changes to screens or `ReceiptLibrary` — think about what differs between them (OAuth vs. none, confirmed upload vs. not, path-based vs. id-based items, rename support) and model those as capabilities, not special cases.
- **Existing code to start from:** `apps/ios/DatoReceipt/Services/` (`RemoteStore` protocol, the Files-based store, `ReceiptLibrary` with the replace-safety rule from #9), `App/AppServices*.swift` (where real vs. sample services are chosen), Nastavení screen and its view model. Keep the design-system / MVVM / services layering (`apps/ios/README.md`).
- **MSAL:** SPM package `AzureAD/microsoft-authentication-library-for-objc`; check the current setup steps (keychain access group `com.microsoft.adalcache`, `CFBundleURLTypes` with `msauth.$(PRODUCT_BUNDLE_IDENTIFIER)`, `LSApplicationQueriesSchemes` `msauthv2`/`msauthv3`, `MSALPublicClientApplication.handleMSALResponse` in the app's URL handler). If MSAL in XcodeGen/CI costs too much time, a PKCE flow with `ASWebAuthenticationSession` and keychain storage is acceptable — justify in the handoff. The app registration currently allows only the Zajdasoft tenant; the authority must be one config value so it can switch to `common` later.
- **Graph:** `PUT /me/drive/root:/Účtenky/<y>/<m>/<name>.pdf:/content` (path segments URL-encoded), `DELETE /me/drive/items/<id>`, upload session for >4 MB; folders are created by the path upload. Store the drive item id as the remote reference. A 2xx with the item = confirmed stored (R1).
- **UI tests** keep using sample services (launch argument) — add a sample provider so the Úložiště section and the choose-provider step get screenshots in light and dark.
- `gh api` REST works for CI. Normal pushes only.

## Tasks
- [ ] `StorageProvider` protocol + registry + persisted active provider; `ReceiptLibrary` and `Receipt` move to it (provider id + remote reference)
- [ ] OneDrive provider: auth service (keychain, silent refresh, sign-in/out; URL scheme, `LSApplicationQueriesSchemes`, keychain group as MSAL requires), Graph upload/delete/rename, offline queue
- [ ] Local-folder provider
- [ ] Nastavení → Úložiště (choose provider, account/folder, sign in/out); first save asks to choose
- [ ] Tests: provider contract tests run against every provider's fake; Graph over a fake HTTP layer (URL-encoded diacritics, 401 → refresh → retry, conflict, offline queue); R1 by capability
- [ ] CI green; TestFlight build

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

## Commit log

- (none yet)

## Notes back to analysis

(none yet)

## Review

(reviewer appends a dated entry per run)

## UAT

(after review)
