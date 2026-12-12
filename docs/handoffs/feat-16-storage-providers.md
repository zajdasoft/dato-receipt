# Handoff: iOS: storage providers as a strategy — OneDrive (Graph) and local folder first (#16)

**Branch:** `feat/16-storage-providers` (stacked on `feat/14-ios-scanner`; PR base is that branch)
**Issue:** #16 — https://github.com/zajdasoft/dato-receipt/issues/16
**Started:** 2026-12-06
**Status:** completed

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
- [x] `StorageProvider` protocol + registry + persisted active provider; `ReceiptLibrary` and `Receipt` move to it (provider id + remote reference) — `c61df67`
- [x] OneDrive provider: auth service (keychain, silent refresh, sign-in/out), Graph upload/delete/rename, offline queue — `c61df67`. ~~URL scheme, `LSApplicationQueriesSchemes`, keychain group as MSAL requires~~ — superseded 2026-12-06: PKCE with `ASWebAuthenticationSession` instead of MSAL (see Questions); it needs none of the three.
- [x] Local-folder provider — `c61df67`
- [x] Nastavení → Úložiště (choose provider, account/folder, sign in/out); first save asks to choose — `c61df67`
- [x] Tests: provider contract tests run against every provider's fake; Graph over a fake HTTP layer (URL-encoded diacritics, 401 → refresh → retry, conflict, offline queue); R1 by capability — `d255854` (written first, failing)
- [ ] ~~CI green; TestFlight build~~ — superseded 2026-12-12: CI is ticked under the review fixes below; TestFlight is the stack build after #21 (design session). Was: **blocked: Actions billing** (2026-12-06). iOS runs 47644420715 (`c61df67`) and 47644452875 (`8916260`) did not start: "The job was not started because recent account payments have failed or your spending limit needs to be increased." Workflow unchanged and no retry commits, per coordinator. Local verification instead: see Notes back to analysis.

### Review fixes and operator decisions (2026-12-12, design session)

Scope added to issue #16 ("Change approved by the operator (2026-12-12, design session)"); findings in § Review (2026-12-12). Tests first.

- [x] Merge `origin/feat/14-ios-scanner` (`33e8639`, the #14 review fixes) — `bb3465a`; iOS CI run 49006705055 green on `749aef1`
- [x] Tests first (failing: they did not compile against the old API) — `7811d94`
- [x] R1: stored only when the provider confirmed this version (`ReceiptLibrary.swift` replace/refresh paths, `OneDriveProvider.swift` existence check) — test for a same-name replace or correction whose upload failed — `561cbff`. Fixed in `ReceiptLibrary`, not in the provider: a receipt whose new PDF goes to the same path as an earlier one carries `remoteMayHoldOlderVersion` (Optional, so old indexes read), and `refresh` uploads it again instead of trusting `status`; only the upload's answer clears it.
- [x] Sign-out final: a refresh in flight does not restore tokens (`MicrosoftSignIn.swift`) — test — `a6c3752` (a sign-out counter checked before the refreshed tokens are kept; the refresh task is cancelled)
- [x] Odstranit offline / signed out: local delete now, remote delete queued (`ReceiptLibrary.swift`) — test — `561cbff`. Queue in `ReceiptStore.pendingRemoteDeletes`, persisted by `FileReceiptStore` in `remote-deletes.json` (atomic write, R2), written before the receipt leaves the index and rolled back if the phone-side delete fails; run on every `refreshUploads()`. Names in the queue stay taken, so a new receipt never gets a path the queued delete would later remove.
- [x] Pre-provider corrections not re-checked forever (`ReceiptLibrary.swift`) — test — `561cbff` (files without a provider id are let go; a receipt is refreshed for its superseded files only when a provider here has one of them)
- [x] Drop the paper message everywhere (Uloženo, list, strings cs/en); storage state only; rewrite R1 in `docs/review-rules.md` — `20b0552`
- [x] Build-13 UAT: loader on first save; signed-out vs no-signal states with sign-in action; delete prompt names the receipt's storage — tests — `20b0552`
- [x] `WebAuthenticationSignIn` without the deprecated initialiser — `9ff1590` (no unit test: the system sheet is not reachable from XCTest; the `#available(iOS 17.4, *)` branch keeps iOS 17.0–17.3 on the old initialiser)
- [x] Status and B2: CI tick; TestFlight is the stack build after #21; commit log complete; PR body shows results (R7); no "Generated by" footer — 2026-12-12 (cloud session): CI ticked below; TestFlight for #16 is covered by the stack's build, which cowork pushes from the #22 head after #21 (no TestFlight run on this branch); commit log complete; PR #17 body links run 49008462003 and its `ios-screenshots` artifact and names the screenshots (R7). ~~no "Generated by" footer~~ — superseded 2026-12-12: the old footer is gone from the body written here, and none is added; the environment's proxy may re-append one to anything written through the API, which the coordinator accepted as known.
- [x] CI green — iOS run 49008462003 on `20b0552` (https://github.com/zajdasoft/dato-receipt/actions/runs/49008462003): "Decide whether iOS changed" and "Simulator build and tests" both `success` (check-runs on `20b0552`). `0b71c93` and later are handoff-only.

### Round-2 should-fixes (2026-12-12, cloud session)

Scope: § Resolution (2026-12-12, round-2 should-fixes); issue #16 "Added scope (2026-12-12, review round 2)". Tests first.

- [x] Tests first (failing) — refresh races (correction, replaced scan, Odstranit), Detail not waiting for the storage, the two `MicrosoftSignIn` nits — `fb09fd1`
- [x] S-R2-1: `refresh` re-reads the receipt before saving; gone → no save; changed meanwhile → no save (`ReceiptLibrary.swift`) — `5bf7a15`. Dropped, not merged: the newer record is the one the next tick asks about, so nothing is lost but one tick. `refreshUpload` answers `nil` for a receipt deleted meanwhile (its callers already handle `nil`). Tests: `testARefreshInFlightDoesNotUndoACorrection`, `…DoesNotUndoAReplacedScan` (flag kept, not stored), `…DoesNotBringADeletedReceiptBack`.
- [x] S-R2-2: Odstranit does not run the remote deletes inline; the list poller runs them (`ReceiptLibrary.swift`) — `5bf7a15`. Test: `DetailViewModelTests.testOdstranitGoesBackWhileARemoteDeleteIsInFlight`.
- [x] Nits: `refreshed`'s refused branch checks `signOuts`; `accessToken`'s `defer` clears only its own task (`MicrosoftSignIn.swift`) — `155f456`. Tests: `OneDriveProviderTests.testARefusalOfAnOldRefreshLeavesANewSignInAlone`, `…testAnOldRefreshEndingDoesNotForgetTheNewOne`.
- [x] CI green — iOS run 49016962753 on `d35641f` (https://github.com/zajdasoft/dato-receipt/actions/runs/49016962753): "Decide whether iOS changed" and "Simulator build and tests" both `success`. Later commits are handoff-only.

### Round 3 — the remaining races (2026-12-12, cloud session)

Scope: § Resolution (2026-12-12, round 3 — the remaining races); issue #16 "Added scope (2026-12-12, round 3)". Tests first.

- [x] Tests first (failing) — `50de629`: `ReceiptLibraryTests.testACorrectionRenamingBackWhileARefreshDeletesTheEarlierFileKeepsTheNewUpload`, `…testARefreshDoesNotDeleteAFileThatIsNowTheReceiptsCurrentOne`, `…testAReceiptDeletedWhileItsUploadIsInFlightStaysDeletedAndTheUploadedFileIsQueued`, `OneDriveProviderTests.testAFileThisVersionDidNotUploadIsNotTakenAsStored`, `ReceiptLibraryStorageTests.testAnUnknownFileAtTheSamePathIsNotTakenAsThisReceiptStoredOnOneDrive`. All five failed on `50de629` for the race they name.
- [x] S-R3-1: a refresh never deletes the receipt's current file (`ReceiptLibrary.swift`) — `a543d26`. Both remedies the Resolution names: (1) `refresh` reads the record again after every storage answer and stops when it changed or is gone, and each superseded delete first checks that the stored record still lists the file as earlier and not as its current file (`isStillSuperseded`); (2) a receipt's own earlier names still to be deleted stay taken, so a correction back to "Lana" while `…_Lana.pdf` waits for its delete gets `…_Lana_2.pdf`. (1) alone leaves a window where a DELETE already sent meets the correction's PUT at Graph (and a delete by item id would hit the replaced file, since Graph keeps the id); (2) closes it.
- [x] S-R3-2: `storeAndUpload` does not save a receipt deleted while its upload was in flight; it queues the uploaded file, with the reference the upload answered, for remote delete (`ReceiptLibrary.swift`) — `a543d26`.
- [x] S-R3-3: OneDrive's `status` is `.stored` only when the GET answers with the item id this version's upload returned; no reference or another id is `.missing`, so the library uploads again (`OneDriveProvider.swift`; the rule is stated on `StorageProvider.status`) — `a543d26`. An upload whose answer was lost is therefore uploaded once more, which is harmless (same bytes, same path).
- [x] CI green — iOS run 49019681493 on `a543d26` (https://github.com/zajdasoft/dato-receipt/actions/runs/49019681493): "Decide whether iOS changed" and "Simulator build and tests" both `success`. Later commits are handoff-only.

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

- Q (2026-12-06): **MSAL or PKCE?** Decided **PKCE with `ASWebAuthenticationSession`** (allowed by the Notes), for the demo's sake: (1) no SPM package to resolve on every macOS run; (2) MSAL wants the `com.microsoft.adalcache` keychain-sharing entitlement, and `testflight.yml` archives **unsigned** and signs at export, so whether that entitlement survives into the TestFlight build could not be checked before tomorrow. A silent keychain failure in MSAL would only show on the phone. (3) The whole flow (authorize URL, code + verifier, refresh, 401 retry, revoked refresh token) runs against `FakeMicrosoftCloud` in the unit tests. Cost: no broker (Authenticator) SSO and no Conditional Access device compliance. Revisit with MSAL if the Zajdasoft tenant requires a compliant device. Same redirect URI as MSAL would use (`msauth.com.zajdasoft.dato.receipt://auth`), so switching later needs no Entra change.
  A (2026-12-12, design session): PKCE stays; MSAL/SSO perhaps in a paid version — operator: "zatím OK, to budeme řešit třeba v placené verzi..."
- Q (2026-12-06): **"Na mém iPhonu" confirms immediately vs. R1.** R1 (a blocker) allows "Papír můžeš vyhodit" only when the receipt is in two places, local store and remote. A folder on the same phone is not a second place. Decided: the local provider writes at once (no waiting state), but it lacks the `confirmsStorage` capability, so Uloženo shows "Uloženo do složky. Kopie mimo telefon zatím není. Papír si zatím nech." and the list shows "Ve složce". If analysis wants the local folder to count as a second place, that is an R1 change for the review rules, not code.
  A (2026-12-12, design session): moot — the app drops the paper message altogether (see Resolution 2026-12-12).
- Q (2026-12-06): **Files folder picker: retired.** OneDrive cannot be picked there, and iCloud Drive gets a native provider (later ticket). Keeping the picker would have meant a third provider with security-scoped bookmarks and an unconfirmed state, all for no target in use. `FolderRemoteStore`, its tests and the `folder.*` / `settings.oneDrive.*` strings are removed. Receipts saved through it on the operator's phone keep `providerId == nil`: they stay listed, are never re-uploaded, and Odstranit removes them from the phone only. Their files stay in the old folder.
  A (2026-12-12, design session): confirmed by the operator — "potvrzuji ostatní".
- Q (2026-12-06): **Capabilities.** Modelled `needsSignIn`, `confirmsStorage` and `deletes`. Rename is "store new, then delete old after confirmed" in `ReceiptLibrary` (unchanged from #9), so it is available exactly when `deletes` is, and no separate "can rename" capability is needed. A native rename (Graph PATCH) would be an optimisation later. "Ensure folder" is inside `upload` (Graph creates the folders on a path PUT; the local folder creates them), so it is not a separate operation.
  A (2026-12-12, design session): confirmed by the operator — "potvrzuji ostatní".
- Q (2026-12-06): **Corrections after switching provider** stay with the receipt's own provider (migration is a later ticket); only new receipts go to the newly chosen one. A receipt whose provider this build does not have moves to the chosen one on correction.
  A (2026-12-12, design session): confirmed by the operator — "potvrzuji ostatní".
- Q (2026-12-06): **Checkpoint after the failing tests skipped**, as in #14, because of the time box; the tests are listed in `d255854`.
- Q (2026-12-12): **Texts chosen for the storage states** (cs / en), no paper anywhere: Uloženo stored "Uloženo na %@." / "Saved to %@." (provider name); waiting "Uloženo v telefonu." + "Nahraju, až bude signál." / "I'll upload it when there's signal."; signed out "Uloženo v telefonu." + "Nahraju na %@, až se přihlásíš." / "I'll upload it to %@ once you sign in." with a **Přihlásit** button; folder on the phone "Uloženo do složky." + "Kopie mimo telefon zatím není."; list/Detail badge "Čeká na přihlášení" / "Waiting for sign-in" next to the unchanged "Čeká na nahrání". Delete prompt: "Smaže se z telefonu i ze zvoleného úložiště (%@)." (name in brackets, so no Czech declension of provider names), or "Smaže se z telefonu. Soubor v úložišti zůstane, kde je." for a storage that cannot delete or a receipt from before providers. Saving shows a spinner with "Ukládám…" in the Uložit button. Analysis may reword; the keys stay.
- Q (2026-12-12): **Where Přihlásit shows**: on Uloženo and on the receipt's Detail, where the signed-out state is shown as text; the list row shows only the distinct badge (tap → Detail → Přihlásit). Both reuse `StorageChoiceViewModel.signIn`, then ask the storage at once.
- Q (2026-12-12): **Tests changed because acceptance 10 reverses them** (not paper tests, so listed here): `ReceiptLibraryTests.testWhenTheStorageCannotDeleteThePhoneKeepsTheReceipt` became `testWhenThePhoneCannotDeleteTheReceiptStaysAndNothingIsQueued` (the subject moved to a phone-side failure); `DetailViewModelTests.testAFailedDeleteStaysAndSaysSo` keeps its name, now with the phone-side failure. Their old subject — a storage that cannot delete blocks Odstranit — is what acceptance 10 removes; the new `testOfflineDeleting…` / `testOfflineConfirming…` tests assert the opposite.
- Q (2026-12-12): **Paper-only test removed**: `DoneViewModelTests.testOnlyTheStoredTextsSayThePaperCanGo` (replaced by `testNoTextOfTheSavedScreenMentionsThePaper` and `LocalizationTests.testNoStorageTextMentionsThePaper`). Paper assertions swapped for the storage-state text in `DoneViewModelTests` (three tests renamed, `paperCanBeThrownAway` → `isStored`), `ReceiptLibraryStorageTests.testAProviderThatCannotConfirmNeverLetsThePaperGo` → `…NeverReportsStored`, `FlowUITests` (two tests renamed) and `ScreenWalkUITests` ("Uloženo na OneDrive").
- Q (2026-12-12): **`docs/design.md`** § The experience quoted the two paper messages; synced to the new texts with the operator's reason. The root `README.md` pitch ("so the paper can go straight to the bin") and design.md § Goal (why the paper is worthless) describe the product, not app text; left as they are for analysis to decide.
- Q (2026-12-12, round 2): **Tests changed because S-R2-2 reverses them.** `ReceiptLibraryTests.testDeletingRemovesTheReceiptFromThePhoneAndTheStorage`, `…testDeletingAReceiptWithAnOldFileStillWaitingDeletesBoth`, `ReceiptLibraryStorageTests.testExistingReceiptsStayWithTheirProviderAfterSwitching` and `DetailViewModelTests.testConfirmingDeletesOnThePhoneAndInTheStorage` asserted the remote delete right after `delete`; they now run `refreshUploads()` (the poller's tick) before asserting it, and the first and last also assert the file is queued, not yet deleted. Fakes: `FakeStorageProvider` holds status requests and deletes on demand; `FakeMicrosoftCloud` holds only refresh-token requests (a sign-in's code redemption goes through) and can release the oldest held one.
- Q (2026-12-12, round 3): **What `storeAndUpload` returns for a receipt deleted mid-upload.** It returns the `SavedReceipt` as before (no throw), so the screen that saved behaves as today; throwing would show Describe's save-failed text for a save that did not fail. Uloženo's next `refreshUpload(of:)` then answers `nil`. Analysis may prefer a dedicated outcome; see Notes back to analysis.
- Q (2026-12-12, round 2): **Poller, not a detached task, for S-R2-2.** Odstranit always returns to the list, whose `keepUploadsFresh` runs `refreshUploads()` (queued deletes first) on appearing and every 3 s. A detached task would run alongside the poller's own `runPendingRemoteDeletes`, deleting the same file twice; the poller alone keeps one runner.

## Resolution (2026-12-12)

Design session record: `docs/sessions/2026-12-12-ios-stack.md` (PR #29). On the implementer's decisions in Questions, the operator said:

> "přemýšlím, jestli potřebujeme SSO... možná odebereme to "papír můžeš vyhodit / nechej" to ať si řeší uživatel sám... to není naše starost, appka má jen naskenovat uložit, potvrtdit uložení...  potvrzuji ostatní"

- Confirmed: Files folder picker retired; capabilities `needsSignIn` / `confirmsStorage` / `deletes`; corrections stay with the receipt's own provider.
- Read back and confirmed by the operator: "zatím OK, to budeme řešit třeba v placené verzi..."
  - **PKCE stays.** MSAL (broker SSO, Conditional Access) only when a tenant requires it, perhaps in a paid version. No Entra change.
  - **No paper message.** The app says nothing about the paper; that is the user's concern. After saving it shows only the storage state: stored (e.g. "Uloženo na OneDrive") once the provider confirms, otherwise waiting for upload. R1 changes from "never say throw the paper away" to "never say stored before the provider confirmed". Code change after the feature freeze, as a ticket of its own; `docs/review-rules.md` R1 and `docs/design.md` are updated with the 1.0 scope.

## Resolution (2026-12-12, round-2 should-fixes)

Cowork (cloud session that took over from the Mac session), per the operator's standing decision in the design session: "udělejeme postupně A i B - ať to máme čisté". Round 2's Should fix 1 and 2 and the two `MicrosoftSignIn` nits are fixed on this branch before the stack goes on, not ticketed:

- **S-R2-1 (refresh write-back race).** `refresh` must not save a stale snapshot. Re-read the receipt from the store just before saving; if it is gone, drop the save; if it changed since the refresh started (description, remote file, scan, `remoteMayHoldOlderVersion`, state set by another path), drop or merge only the upload outcome onto the current record. Tests: a refresh in flight across `updateDescription`/`replaceScan` does not restore the old record or clear the flag; a refresh in flight across Odstranit does not bring the receipt back.
- **S-R2-2 (Odstranit waits for remote deletes).** Odstranit leaves Detail as soon as the receipt is off the phone and queued; the queued remote deletes run on the poller (or a detached task), not inline. Test: Detail returns while a remote delete is still in flight.
- **Nits:** `refreshed`'s `refused` branch checks `signOuts` before signing out; `accessToken`'s `defer` clears only its own refresh task. Tests for both.

Out of scope: anything else. Status goes back to `in-progress` for this round and to `completed` with CI green.

## Resolution (2026-12-12, round 3 — the remaining races)

Cowork, per the operator's standing "A i B - ať to máme čisté": the two races the implementer found in round 2 (Notes back to analysis) and the reviewer's round-2 same-path nit are fixed on this branch now, not ticketed — one is an R1 case.

- **S-R3-1 (superseded delete vs. rename back).** A refresh must never delete a remote file that is now the receipt's current file. Re-read the stored record immediately before each superseded delete and skip any path equal to the current remote file (or keep a receipt's superseded names taken). Test: a correction renaming back to an earlier name while a refresh deletes superseded files keeps the new upload, and the record is stored only on its own confirmation.
- **S-R3-2 (upload's final save vs. Odstranit).** `storeAndUpload`'s save after the upload must not bring back a receipt deleted while the upload was in flight; when the receipt is gone, queue the just-uploaded file for remote delete instead. Test: Odstranit during an in-flight upload leaves no receipt and the uploaded file queued for delete.
- **S-R3-3 (reviewer nit: unknown file at the same path counts as stored).** A GET 200 on a path the receipt has never uploaded to with this version must not confirm it; align with the per-version rule (R1). Test over `FakeMicrosoftCloud`.

Status back to `in-progress` for this round, `completed` with CI green. Nothing else.

## Handover (2026-12-12)

The Mac session stopped here on the coordinator's instruction (machine restart); the rest moves to a cloud session.

- **Done:** base merge (`bb3465a`, CI 49006705055 green), tests first (`7811d94`), every review-fix task (`561cbff`, `a6c3752`, `9ff1590`, `20b0552`), handoff updated. Rust fmt/clippy/test (155) green locally on `20b0552`; local Swift check as in Notes back to analysis.
- **In flight:** iOS CI run 49008462003 on `20b0552` (https://github.com/zajdasoft/dato-receipt/actions/runs/49008462003) — not finished at handover. If red, fix on this branch (SwiftUI views and the String Catalog were checked only by CI).
- **Left:** (1) tick "CI green" with the run id once 49008462003 (or a fix run) is green; (2) PR #17 body: show results (R7, link the `ios-screenshots` artifact of the green run: Uloženo, offline, on-the-phone, delete prompt, Úložiště) and remove the "Generated by" footer; (3) set Status `completed`. PR stays a draft; nothing merged.
- **Handover done (2026-12-12, cloud session):** all three items closed. Run 49008462003 green on `20b0552`; PR #17 body updated (R7); Status `completed`. No app code changed. PR #17 stays a draft for the reviewer.

### Screenshot check (2026-12-12, cloud session)

Artifact `ios-screenshots` (id 16631787835) of run 49008462003, 24 PNGs. Looked at, light and dark where both exist:

- `05-ulozeno` / `05-ulozeno-dark` — "Uloženo na OneDrive." + "Sken je v telefonu i v úložišti.", path OneDrive › Účtenky › 2026 › 12. Readable in both.
- `05-ulozeno-offline` — "Uloženo v telefonu." + "Nahraju, až bude signál." in the warning tone. No paper text.
- `05-ulozeno-v-telefonu` — "Uloženo do složky." + "Kopie mimo telefon zatím není.", path Na mém iPhonu › Účtenky › 2026 › 12.
- `01-ucty` — the list badge "Čeká na přihlášení" (signed-out) is told apart from "Uloženo".
- `07-nastaveni-odhlaseno` — Úložiště: OneDrive "Nepřihlášeno" with **Přihlásit**; Na mém iPhonu with Vybrat; footer names the active storage.
- `07-nastaveni-onedrive` / `-dark` — account e-mail with Odhlásit. Readable in both.
- `06-detail-odstranit` — "Smaže se z telefonu i ze zvoleného úložiště (OneDrive)." with Nechat / Odstranit.
- `04-popis-uloziste` / `-dark` — the first-save choice "Kam ukládat účtenky?".

Verdict: **no defect**; the storage states match the texts in Questions (2026-12-12) and nothing mentions the paper. The receipt names without diacritics on Uloženo ("Kava", "Kancelarske potreby") are what `FlowUITests` types, not the app stripping them. Gap, not a defect: no screenshot shows the Uloženo or Detail signed-out state with its Přihlásit button (only the list badge and Nastavení do); see Notes back to analysis.

## Commit log

- `d255854` test(ios): storage provider contract, OneDrive over a fake Microsoft cloud, first-save choice (#16, failing)
- `c61df67` feat(ios): storage providers as a strategy, with OneDrive (Graph) and a folder on the phone
- `8916260` chore(handoff): #16 tasks ticked, decisions logged, CI pending
- `75fe3d7` test(ios): fakes keep the item id on replace and report a file by its last call
- `2a0080b`, `4366a72`, `9124b5a` — handoff-only commits (CI blocked by billing, operator resolution, PKCE / no paper message)
- `6b3866a` chore: merge feat/14-ios-scanner (with main) into feat/16-storage-providers
- `d9b38a8` chore: merge feat/14-ios-scanner into feat/16-storage-providers
- `f5f1172` chore(handoff): reviewer findings #16
- `33e84c9` chore(handoff): #16 review fixes scope 2026-12-12
- `bb3465a` chore: merge feat/14-ios-scanner into feat/16-storage-providers (base at `33e8639`, the #14 review fixes). Conflicts resolved keeping both sides: `DatoReceiptApp.swift` uses #14's `ServiceChoice` (unit-test host on sample services) and carries #16's `--sample-no-storage` as `ServiceChoice.sample(offline:noStorage:)`, `noStorage` defaulting to `false`; `SettingsViewModelTests.swift` drops both the #14-removed `notYetSupported` test and the #16-retired folder-picker tests (each side had removed its subject); `README.md` intro merged. Rust fmt/clippy/test (155) green locally.
- `749aef1` chore(handoff): #16 base merged, commit log complete — iOS CI run 49006705055 green
- `7811d94` test(ios): review fixes for #16 — R1 per version, final sign-out, offline delete, storage states, no paper message (failing)
- `561cbff` fix(ios): stored only when this version is confirmed; Odstranit offline queues the remote delete; pre-provider files let go
- `a6c3752` fix(ios): Odhlásit is final while a token refresh is in flight
- `9ff1590` refactor(ios): sign-in sheet uses the iOS 17.4 callback initialiser when available
- `20b0552` feat(ios): storage state only, no paper message; signed out told apart with Přihlásit; delete prompt names the storage; saving shows progress — iOS CI run 49008462003 green
- `0b71c93` chore(handoff): #16 review fixes done, CI in flight, handover
- `chore(handoff): mark completed` (2026-12-12, cloud session) — CI ticked, screenshot check, Status `completed`; the commit after `0b71c93`
- `fb09fd1` test(ios): round-2 should-fixes for #16 — refresh races, Odstranit not waiting, sign-in nits (failing)
- `5bf7a15` fix(ios): a refresh never saves over a newer or deleted receipt; Odstranit leaves remote deletes to the poller
- `155f456` fix(ios): a stale refresh neither signs a new session out nor forgets its refresh
- `d35641f` chore(handoff): #16 round-2 should-fixes ticked, CI pending — iOS CI run 49016962753 green
- `chore(handoff): mark completed` (2026-12-12, round 2) — CI ticked, Status `completed`; the commit after `d35641f`
- `2f90cd5` chore(handoff): #16 round-3 scope — remaining races
- `50de629` test(ios): round-3 races for #16 — rename back vs. superseded delete, upload vs. Odstranit, unknown file at the path (failing)
- `a543d26` fix(ios): a refresh never deletes the receipt's current file; Odstranit during an upload stays; stored only for this version's item
- `chore(handoff): mark completed` (2026-12-12, round 3) — tasks ticked, CI 49019681493 green, Status `completed`; the commit after `a543d26`

## Notes back to analysis

- ~~**Verification without CI (2026-12-06).**~~ Swift 6.2.3 on Linux, in a throwaway SwiftPM package outside the repository (shims for `LocalizedStringResource`, CryptoKit's SHA-256 and FoundationNetworking). It compiled the Foundation-only app sources in Swift 6 language mode: model, protocols, `ReceiptLibrary`, registry, `LocalFolderProvider`, `MicrosoftSignIn`, `OneDriveProvider`, `SampleStorageProvider`, `URLSessionTransport`, `StorageChoiceViewModel`, `DescribeViewModel`, `DoneViewModel`, labels, navigation state, live configuration. It ran **68 unit tests, 0 failures**: provider contract ×5 providers, OneDrive over `FakeMicrosoftCloud`, registry, library over providers, storage choice, Describe, and all existing `ReceiptLibraryTests`. The run found two bugs in the fakes (fixed in the fakes commit). Rust: `cargo fmt --check`, `clippy -D warnings`, `cargo test --workspace` green (no Rust changed). **Not verified anywhere yet:** the SwiftUI views (`StorageChoiceList`, Settings, the Describe sheet), `KeychainTokenStore`, `WebAuthenticationSignIn`, the string catalog compile, ArchitectureTests and ThemeUsageTests, UI tests and screenshots. Those need the macOS runner, so the first green `ios.yml` run is still owed before review and TestFlight. — superseded 2026-12-12: iOS CI has run green since (runs 48972660845, 49006705055 and the review-fix run below); kept for the record.
- **Review fixes, local check (2026-12-12).** Before CI, the Foundation-only sources (models, services, view models, OneDrive, 45 files) and the unit tests that need no bundle were compiled with the macOS Command Line Tools' `swiftc` in Swift 6 mode against a small XCTest stand-in in the scratch folder (no Xcode on this machine): 157 tests, 146 pass; the 11 that fail there read the compiled String Catalog, which only the app bundle has (they run on CI). SwiftUI views were checked only by CI.
- **Pre-existing, not changed here:** `refresh` works from a snapshot of the receipt and saves it whole, so a refresh running while `storeAndUpload` of the same receipt is under way (list polling under a pushed screen) can write back the older state. Not seen in a test; worth a ticket if UAT shows a receipt flipping back.
- **Product text outside the app:** the root `README.md` still says "so the paper can go straight to the bin", and `docs/design.md` § Goal explains why the paper is worthless. Both describe the product, not app text, so they were left for analysis.
- **Entra side (operator).** App `05d7942e-1458-4fca-8621-1b65fe80b9be`, under Authentication: the platform **iOS / macOS** with bundle id `com.zajdasoft.dato.receipt`, which yields the redirect `msauth.com.zajdasoft.dato.receipt://auth` (or that URI under "Mobile and desktop applications"). Under API permissions: delegated Microsoft Graph `Files.ReadWrite`, `User.Read`, `offline_access`, with consent (user consent, or admin consent if the tenant blocks user consent). No client secret is used. "Allow public client flows" is not needed for the auth code + PKCE flow. Supported account types: this tenant for now; `tenant` in `App/OneDriveConfiguration+Live.swift` becomes `common` when the registration accepts all accounts.
- **Offline queue runs while the app is open.** Pending receipts are asked about every 3 s on the list and 2 s on Uloženo; nothing uploads while the app is in the background (no background task). A `BGTask` / network-path trigger would be a later ticket.
- **Receipts from the #9 folder picker** on the operator's phone have no provider id: they stay listed and are not re-uploaded (see Questions). A migration ticket could re-upload them to the chosen provider.
- **No broker SSO.** Without MSAL there is no Microsoft Authenticator sign-in; if the tenant enforces Conditional Access with device compliance, sign-in will be refused and MSAL (with its keychain group entitlement checked in the TestFlight signing path) becomes the follow-up.
- **Screenshots of the signed-out Přihlásit on Uloženo / Detail (2026-12-12).** Run 49008462003 shows the signed-out state only as the list badge and in Nastavení. A `05-ulozeno-odhlaseno` capture in `FlowUITests` would make the Build-13 UAT item visible in CI; worth adding with the next UI-test change, not a blocker here.
- **Round 2, local check (2026-12-12, cloud session).** Swift 6.2.3 on Linux in the scratch SwiftPM package (as on 2026-12-06), now also with `DetailViewModel` and its tests: 95 tests, 94 pass; the one failure (`testTheDeletePromptNamesTheReceiptsOwnStorage`) reads the compiled String Catalog, which only the app bundle has. The new tests all failed on `fb09fd1` before the fixes. Rust: fmt, clippy `-D warnings`, `cargo test --workspace` (155) green.
- **Round 2, a race left open (not in this round's scope).** `removeSupersededFiles` inside a refresh deletes an earlier file without re-reading the store first. If a correction in flight at that moment renames the receipt *back* to that earlier name (its own superseded names are not taken), the refresh can delete the file the correction just uploaded, while the record says stored. Narrow (a rename back to an earlier name within one refresh), but an R1 case; a re-check of the stored record just before each superseded delete, or keeping a receipt's own superseded names taken, would close it. Same family: `storeAndUpload`'s final save can bring back a receipt deleted while its upload was in flight (saving from Uloženo/Describe, then Odstranit on Detail before the upload answers). Worth one ticket with the reviewer's GET-200 nit.
- **Round 3, local check (2026-12-12, cloud session).** Scratch SwiftPM package (Swift 6.2.3, Linux): 100 tests, 99 pass; the one failure is the String Catalog test as in round 2. Rust: fmt, clippy `-D warnings`, `cargo test --workspace` (155) green.
- **Round 3, same root cause, fixed with S-R3-1.** The re-read after the storage's answer also stops a refresh from uploading its older path again: before, a refresh holding the pre-correction record that got `.missing` re-uploaded the old file after the correction had deleted it, leaving an orphan with the old description in OneDrive.
- **Round 3, left open (not this round's scope).**
  - `storeAndUpload`'s final save still overwrites a record changed by another write while its upload was in flight (two corrections of one receipt overlapping). Same family as S-R2-1/S-R3-2 but not reachable from one screen at a time; a ticket if UAT shows it.
  - S-R3-3 makes the app upload over an unknown file at its path; Graph's PUT replaces it. A second phone with a receipt of the same minute and description would have its file overwritten. `@microsoft.graph.conflictBehavior=fail` plus a fresh name on 409 would avoid that; worth its own ticket with the multi-device story.
  - A receipt deleted mid-upload still reaches Uloženo (replacement) or Detail (correction) with the receipt gone; a dedicated `SavedReceipt` outcome would let the screen say so. UI follow-up, not a data issue.
- ~~**`ASWebAuthenticationSession(url:callbackURLScheme:)`** is deprecated in iOS 17.4 (warning only); the replacement initialiser needs an `if #available` branch, a small cleanup.~~ — superseded 2026-12-12: done in `9ff1590`.

## Review

(reviewer appends a dated entry per run)

## Review (2026-12-12)

Reviewed the head `d9b38a8` against the base `feat/14-ios-scanner`: 59 files, +3051/−782. The operator approved this review in the design session (`docs/sessions/2026-12-12-ios-stack.md`). Feature freeze: review only. The PR stays a draft and nothing is merged.

**Verdict: blocked.** One process blocker (B2) and one R1 blocker.

### Gate
- Status is `in-progress`. The last Task ("CI green; TestFlight build") is unticked. **Blocker** (B2).
- The Tasks match the commits on the branch: `d255854`, `c61df67` and `75fe3d7` (the fakes fix, which belongs to the Tests task). The other commits are handoff-only commits and merges. The Commit log section does not list `2a0080b`, `4366a72` or `9124b5a`.
- The Scope matches the issue body. Every touched file falls under a Task. No scope creep.
- The issue asked for a "can rename" capability. The handoff drops it, and the operator confirmed that in the Resolution of 2026-12-12. Not a deviation.
- "Notes back to analysis" said the iOS side was unverified. CI has since run on the head: iOS run 48972660845 on `d9b38a8` succeeded, covering the build, the light tests and the dark walk. That note is now stale.

### Core rules
- **B1:** `cargo test --workspace` is green locally; no Rust changed. iOS CI is green on the head (run 48972660845). There are new tests for the contract, for OneDrive over `FakeMicrosoftCloud`, for the registry, the library over providers and the storage choice, and UI tests for the choice. No test covers the R1 case below.
- **B2:** blocker (see the Gate).
- **B3:** clean. The client id and tenant id in `App/OneDriveConfiguration+Live.swift` are public identifiers. No client secret. The tokens in the tests are fakes.
- **B4:** clean. One branch and one PR (#17) for #16. No commits on `main`.

### Project rules
- **R1: blocker.** The app can say "Uloženo" (and today "Papír můžeš vyhodit") when the provider holds a different PDF. Path:
  1. A replaced scan (`DescribeViewModel` `.replacement` → `ReceiptLibrary.replaceScan`, `ReceiptLibrary.swift:72-79`) keeps the same file name. A correction whose ASCII name stays the same does too, for example "Benzín" → "Benzin". `isSameLocation` is true, so nothing is superseded (`:157-162`).
  2. The OneDrive PUT then throws (offline, or signed out) or answers 409/423 (`OneDriveProvider.swift:75-76`). The receipt waits, with `reference == nil`.
  3. The next `refresh` (`ReceiptLibrary.swift:121-124`) asks `OneDriveProvider.status` (`OneDriveProvider.swift:82-93`). A GET on the path answers 200 for the **previous** PDF, so the result is `.stored` and the state becomes `.uploaded`.
  4. The new PDF is never uploaded. Uloženo turns to stored while it polls.

  This breaks R1 as written, and also the restated rule from the Resolution: "never say stored before the provider confirmed". A GET 200 confirms that some file exists at the path, not this receipt's file. Cite: R1, `docs/design.md` (Verification), Resolution 2026-12-12.
- **R2:** clean. `storeAndUpload` writes the PDF and the record before the upload, and saves the reference and state after it. Same as in #9.
- **R3:** not triggered (no change to `receipt-core`).
- **R4:** clean. Graph goes through `HTTPTransport`, tokens through `TokenStore`, the sign-in sheet through `WebSignIn`. The tests use `FakeMicrosoftCloud`, `FakeTokenStore` and `FakeWebSignIn`. No test reaches Microsoft.
- **R5:** not triggered (no Rust diff).
- **R6:** clean. The new `storage.*`, `done.*` and `upload.state.*` strings are complete in `cs` and `en`, kind, and never say "chyba".
- **R7: should fix.** The PR body shows no result. The `ios-screenshots` artifact of run 48972660845 has the Úložiště and storage-choice screens; the body should show or link them.
- **R8:** not triggered.
- **R9:** not triggered.
- **The paper message** is not flagged, per the Resolution 2026-12-12 (a later ticket). Apart from the R1 blocker above, no path says stored before the provider confirmed:
  - `confirmable` maps a `.stored` from a provider without `confirmsStorage` to `.unconfirmed`.
  - `UploadOutcome.init` maps `.uploading` and `.waitingForUpload` to `.pending`.

### Should fix
1. **Odhlásit can be undone by a refresh already in flight.** `MicrosoftSignIn.signOut` (`MicrosoftSignIn.swift:118-122`) sets `refreshing = nil` but does not stop the task. That task then runs `keep(fresh)` (`:131`), which writes the tokens back to the keychain after the sign-out. The list polls every 3 s, so a refresh can be in flight when the user taps Odhlásit. Cite: Acceptance 5.
2. **Odstranit fails as a whole when one remote delete throws** (`ReceiptLibrary.swift:94-99`), for example offline or signed out of OneDrive. The receipt then cannot be removed from the phone. The behaviour is carried over from #9, but a OneDrive delete throws on every offline attempt, where the old folder store rarely failed. Cite: Acceptance 2.
3. **A corrected receipt from before providers is polled forever.** Its old file (`providerId == nil`) goes into `supersededRemoteFiles`. `removeSupersededFiles` keeps it as "remaining" for good (`ReceiptLibrary.swift:189-191`). `refreshUploads` (`:105`) then picks that receipt on every tick and asks its provider each time; for OneDrive that is a Graph GET every 3 s with no end. Cite: R4 (upload queue), handoff Questions ("left where they are").

### Nits
- `ASWebAuthenticationSession(url:callbackURLScheme:)` is deprecated as of iOS 17.4 (`WebAuthenticationSignIn.swift:15`). The implementer already noted it.
- The Commit log section is missing the handoff commits listed in the Gate.

### Labels and PR
- Label `status:in-progress` → `status:reviewer-blocked`.
- The PR stays a draft and its body is unchanged.

## Review (2026-12-12, round 2)

Reviewed the head `6391525` against the base `feat/14-ios-scanner` (`33e8639`, the merge base). The focus was the delta since round 1, `749aef1..6391525`, after the base merge `bb3465a`: 40 files, +983/−138. Then the whole PR again: 74 files, +4038/−852. Feature freeze applies, so this is a review only.

**Verdict: clean pass.** There is no blocker and no open security finding. Two items are should-fix and three are nits.

### Gate
- Status is `completed`. Every Task is ticked with a commit that is on the branch: `bb3465a`, `7811d94`, `561cbff`, `a6c3752`, `9ff1590` and `20b0552`. The old "CI green; TestFlight build" Task is struck through and superseded with a reason; it is not left open. B2 is clean.
- `0b71c93` and `6391525` change only the handoff (`git diff --stat 20b0552..6391525`). The merge `bb3465a` brings in the #14 Rust and Swift changes from the base; they are not part of this PR's diff against the base.
- The Scope matches the issue body. The added scope and acceptance items 8–13 in issue #16 ("Change approved by the operator (2026-12-12, design session)") match the review-fix Tasks one for one. There is no scope creep.
- Notes back to analysis: the implementer flagged the pre-existing snapshot write-back in `refresh`. It is followed up under Should fix 1.

### Round-1 findings, verified
- **R1 blocker: fixed.** `storeAndUpload` sets `remoteMayHoldOlderVersion` when the new file goes to the path of the previous file or of one of the receipt's superseded files (`ReceiptLibrary.swift:197-202`). While the flag is set, `refresh` uploads again instead of trusting `status` (`:157-161`). Only an upload's non-pending answer clears it (`record`, `:331-337`). A 409/423 (`.pending`) or a throw keeps it set. Tests cover the stale-file path:
  - `testAReplacedScanWhoseUploadFailedIsNotStoredOnTheStrengthOfTheOldFile`
  - `testACorrectionKeepingTheNameIsNotStoredOnTheStrengthOfTheOldFile`
  - over `FakeMicrosoftCloud`: `testACorrectionKeepingTheNameIsNotStoredOnOneDriveWhileTheOldFileIsThere` (offline, then 423, then the new bytes land; it asserts the old bytes stay until then)
  - the Optional field decodes from old indexes (asserted in the Codable test).
- **Sign-out final: fixed.** `signOut` bumps `signOuts` and cancels the in-flight task (`MicrosoftSignIn.swift:121-127`). `refreshed` throws before `keep` when a sign-out happened in between (`:133-135`). Test: `testSigningOutDuringATokenRefreshLeavesNoTokens`, which holds the token request mid-flight.
- **Odstranit offline: fixed.** The remote files go into `pendingRemoteDeletes` before the phone-side delete, and are rolled back if that delete fails (`ReceiptLibrary.swift:110-128`). `FileReceiptStore` persists them atomically in `remote-deletes.json` and moves an unreadable list aside, which keeps R2 clean. The queue runs on every `refreshUploads()`. Queued names stay taken. Tests:
  - offline delete, then a later run
  - a run after a restart
  - persistence across a restart
  - the name stays taken
  - signed out over OneDrive, then deleted after sign-in
  - a phone-side failure queues nothing
- **Pre-provider corrections: fixed.** `removeSupersededFiles` lets go of files with `providerId == nil` (`:235-237`). `needsRefresh` ignores superseded files that no provider here has (`:149-152`). Test: `testACorrectedReceiptFromBeforeProvidersIsNotCheckedForever` asserts `statusRequests == 0` after two ticks.
- **Storage states and texts: as specified.**
  - No app text mentions the paper. A grep of the app sources and `Localizable.xcstrings` finds only scanner-hardware "paper"; `LocalizationTests.testNoStorageTextMentionsThePaper` and `DoneViewModelTests.testNoTextOfTheSavedScreenMentionsThePaper` cover it.
  - Signed out is distinct from offline. `ReceiptLibrary.waitsForSignIn` drives this, with the `done.signedOut.message` text, Přihlásit on Uloženo and Detail, and the list badge "Čeká na přihlášení".
  - The delete prompt names the receipt's own provider (`DetailViewModel.deleteMessage`), or says phone-only when that provider cannot delete or is not in this build.
  - The first save shows "Ukládám…".
  - The screenshot check in this handoff agrees with all of this.
- **R1 rewrite consistent with the code.** `docs/review-rules.md` R1 now says "never stored before the provider confirmed this version; an earlier file at the same path, or a provider that cannot confirm, is not a confirmation". The code matches:
  - an earlier file at the same path is handled by `remoteMayHoldOlderVersion`;
  - a provider that cannot confirm goes through `confirmable`, which maps `.stored` without `confirmsStorage` to `.unconfirmed`;
  - `docs/design.md` § The experience matches the new texts.

  The one residual case is listed under Nits.

### Core rules
- **B1: clean.**
  - `cargo fmt --all --check`: clean.
  - `cargo clippy --workspace --all-targets -- -D warnings`: clean.
  - `cargo test --workspace`: 155 passed, 0 failed, run locally on `6391525`.
  - iOS CI run 49008462003 on `20b0552` (the last code commit): "Decide whether iOS changed" and "Simulator build and tests" both `success`.
  - Acceptance items 8–13 each have tests, listed above. Swift was not run locally (no Xcode on Linux).
- **B2:** clean (see the Gate).
- **B3:** clean. There are no new identifiers or secrets, and the tokens in the tests are fakes.
- **B4:** clean. There is one branch and one PR (#17) for #16, and no commits on `main`.

### Project rules
- **R1:** clean; see "Round-1 findings, verified". The race in Should fix 1 is pre-existing debt and needs its own ticket.
- **R2:** clean.
  - `remote-deletes.json` is written atomically before the receipt leaves the index.
  - `storeAndUpload` saves the flag with the record before the upload.
  - A power cut mid-upload leaves `.uploading` with the flag set, so the next refresh uploads again.
- **R3:** not triggered (`receipt-core` is unchanged).
- **R4:** clean. The new paths go through `StorageProvider`, `HTTPTransport` and `TokenStore`, and the tests use `FakeStorageProvider`, `FakeMicrosoftCloud` and `FakeReceiptStore`.
- **R5:** clean (fmt and clippy green). This PR adds no Rust of its own; the Rust in the merged base is green.
- **R6:** clean. The new `done.storedTo.title`, `done.signedOut.message`, `detail.delete.message`, `detail.delete.phoneOnly` and sign-in badge strings are complete in `cs` and `en`, kind, say what happens next, and never say "chyba".
- **R7:** clean (the round-1 should-fix is resolved). The PR body links run 49008462003 and its `ios-screenshots` artifact and names the screenshots.
- **R8:** not triggered.
- **R9:** not triggered (no `scanner-escl2` change in this PR's diff).

### Should fix
1. **`refresh` writes back a whole snapshot, so a slow refresh can undo a concurrent write.** This is pre-existing (Notes back to analysis), but this PR makes it reachable in new ways. `refresh` saves `updated`, built from the receipt it started with (`ReceiptLibrary.swift:176-179`). `FileReceiptStore.save` is an upsert (`FileReceiptStore.swift:37-43`). Two cases:
   - A refresh in flight while `replaceScan`/`updateDescription` runs can save the older record with its old description and path and with `remoteMayHoldOlderVersion` cleared. It can then report stored on the old file's GET 200.
   - Now that Odstranit succeeds offline, a refresh that is in flight on weak signal and changes the state can bring a deleted receipt back into the index after the delete.

   Both are timing races and no test shows them. No open ticket tracks this, so one should be filed (for example, re-read the receipt from the store before saving, and drop the save when it is gone or changed). Cite: R1, R2, Notes back to analysis.
2. **Odstranit waits for every queued remote delete before leaving Detail.** `delete` awaits `runPendingRemoteDeletes()` inline (`ReceiptLibrary.swift:127`), and `DetailViewModel.confirmDelete` goes back only after that (`DetailViewModel.swift:104-105`). Truly offline, this fails fast. On weak signal, each queued file can take up to the 30 s request timeout, plus a token refresh. The user then watches a receipt that is already gone. Leaving the remote run to the poller (or a detached task) would match "removes the receipt from the phone at once". Cite: Acceptance 10.

### Nits
- `MicrosoftSignIn.refreshed` has two related edge cases.
  - The `catch MicrosoftSignInError.refused` branch (`:142`) calls `signOut()` without checking `signOuts`. A stale refresh refused after the user signed out and signed in again would sign the new session out.
  - `defer { refreshing = nil }` in `accessToken` (`:115`) can clear a newer refresh task after a sign-out and sign-in. Both are unlikely, since a sign-out does not revoke the old refresh token.

  Cite: Acceptance 9.
- A file at the same path that the phone does not know about still counts as stored on GET 200. This happens after a reinstall or with a second phone, with the same minute and the same description. The minute prefix makes it very unlikely; a content check (size or hash in `status`) would close it. Worth a line in the ticket from Should fix 1. Cite: R1 ("an earlier file at the same path … is not a confirmation").
- "Smaže se z telefonu i ze zvoleného úložiště (%@)": "zvoleného" reads as the currently chosen storage, while the name is the receipt's own one. For example, "i z úložiště %@" would avoid that. Cite: Acceptance 13.

### Labels and PR
- Label `status:reviewer-blocked` → `status:ready-for-uat`.
- Feature freeze: the PR stays a draft and its body is unchanged.

## Review (2026-12-12, round 3)

Reviewed the delta `9bb5a3c..cca3be7`: two fix rounds, 11 code and test files, +452/−18 outside the handoff. The scope is set by § Resolution (round-2 should-fixes) and § Resolution (round 3 — the remaining races), and by issue #16 "Added scope (2026-12-12, review round 2)" and "Added scope (2026-12-12, round 3)". Feature freeze applies, so this is a review only.

**Verdict: clean pass.** There is no blocker and no open security finding. One item is should-fix (it belongs in #30) and there are two nits.

### Gate
- Status is `completed`. Every round-2 and round-3 Task is ticked with a commit that is on the branch: `fb09fd1`, `5bf7a15`, `155f456`, `50de629` and `a543d26`. `b7c4637`, `d35641f`, `9a18f72`, `2f90cd5` and `cca3be7` change only the handoff. B2 is clean.
- The code commits touch only the files the Resolutions name: `ReceiptLibrary.swift`, `MicrosoftSignIn.swift`, `OneDriveProvider.swift`, the `StorageProvider.status` doc comment, the `DetailViewModel` doc comment, and the fakes and tests. There is no scope creep, and the handoff Scope matches the two "Added scope" sections of the issue.
- Notes back to analysis: the three round-3 open items are filed as #30. #30 covers them: item 1 is overlapping corrections, item 2 is uploading over an unknown file (`conflictBehavior=fail`), item 3 is the screen after a delete mid-upload.

### Round-2 should-fixes, verified
- **S-R2-1: fixed.** `refresh` reads the record again after the storage answers and again after the superseded deletes (`ReceiptLibrary.swift:182-194`). A receipt that is gone returns `nil`, and a changed one returns the current record without saving. Tests cover the three cases: a correction, a replaced scan with the flag kept, and Odstranit.
- **S-R2-2: fixed.** `delete` no longer awaits `runPendingRemoteDeletes` (`:111-128`), so the list poller runs the queue. Test: `DetailViewModelTests.testOdstranitGoesBackWhileARemoteDeleteIsInFlight`.
- **Nits: fixed.**
  - `refreshed`'s refused branch checks `signOuts` before signing out (`MicrosoftSignIn.swift:147-149`).
  - `accessToken`'s `defer` clears only its own task (`:115-119`).
  - Both have tests over `FakeMicrosoftCloud`.

### Round 3, verified
- **S-R3-1: fixed.** `isStillSuperseded` (`:293-299`) checks the stored record just before each delete. A receipt's own superseded names are now taken (`:349-351`), which closes the window of a DELETE already sent. Tests:
  - `testACorrectionRenamingBackWhileARefreshDeletesTheEarlierFileKeepsTheNewUpload` (no delete of the current path after its upload; stored on its own answer)
  - `testARefreshDoesNotDeleteAFileThatIsNowTheReceiptsCurrentOne`
- **S-R3-2: fixed.** After the upload, `storeAndUpload` checks that the receipt still exists (`:238-241`). If it is gone, it queues the uploaded file with the reference the upload answered, through the atomic `savePendingRemoteDeletes`, so R2 holds. Test: `testAReceiptDeletedWhileItsUploadIsInFlightStaysDeletedAndTheUploadedFileIsQueued`, which also asserts that the last call on the path is the delete.
- **S-R3-3: fixed.** `OneDriveProvider.status` answers `.stored` only when the GET's item id equals the stored reference (`OneDriveProvider.swift:91-98`), and the rule is stated on the protocol. Tests: `OneDriveProviderTests.testAFileThisVersionDidNotUploadIsNotTakenAsStored`, and over the library `testAnUnknownFileAtTheSamePathIsNotTakenAsThisReceiptStoredOnOneDrive`. Existing data is not affected: receipts already `.uploaded` are not asked again, and a waiting OneDrive receipt without a reference is uploaded once more (same bytes, same path).
- **Regression check asked for by the coordinator.**
  - *Upload over an unknown file (#30 item 2).* This is not new behaviour. The first upload of every receipt already replaces whatever is at the path: the simple PUT uses Graph's default, and the upload session sets `conflictBehavior: replace` (`OneDriveProvider.swift:144`). S-R3-3 adds the same thing on the retry path only, and in exchange it removes a false "stored" (R1). Tracked in #30.
  - *`…_Lana_2.pdf` on a rename back.* Intended and tested (`ReceiptLibraryTests.swift:177`). It is the second remedy the round-3 Resolution names. No data is lost, and the record is right. It is visible to the user, though, and not only in a race; see Nits.

### Core rules
- **B1: clean.**
  - `cargo fmt --all --check`: clean.
  - `cargo clippy --workspace --all-targets -- -D warnings`: clean.
  - `cargo test --workspace`: 155 passed, 0 failed, run locally on `cca3be7`.
  - iOS CI run 49016962753 on `d35641f` and run 49019681493 on `a543d26`: "Decide whether iOS changed" and "Simulator build and tests" are `success` for both (check-runs).
  - The commits after `a543d26` change only the handoff.
  - Every added-scope item has a test, written failing first (`fb09fd1`, `50de629`). Swift was not run locally (no Xcode on Linux).
- **B2:** clean (see the Gate).
- **B3:** clean. There are no new identifiers or secrets, and the tokens in the tests are fakes.
- **B4:** clean. There is one branch and one PR (#17) for #16.

### Project rules
- **R1:** clean. No new path reports stored without this version's confirmation, and S-R3-3 closes the round-2 same-path nit. Only the user's own Odstranit can leave a "stored" screen for a deleted receipt, which is #30 item 3.
- **R2:** clean. The re-queue goes through the atomic `remote-deletes.json` write. A duplicate queue entry for the same path is harmless, because a file that is not there counts as removed.
- **R3:** not triggered.
- **R4:** clean. Everything goes through `StorageProvider` and `HTTPTransport`. The tests use `FakeStorageProvider` (held status requests and uploads) and `FakeMicrosoftCloud`.
- **R5:** clean (fmt and clippy green; no Rust in the delta).
- **R6:** not triggered (no new strings).
- **R7:** not triggered (no user-visible change beyond file names). The body from round 2 still holds.
- **R8:** not triggered.
- **R9:** not triggered.

### Should fix
1. **A refresh started from a stale snapshot can still upload to an old path.** `refreshUploads` iterates over `store.receipts` read once (`ReceiptLibrary.swift:134`). A receipt later in the loop can therefore be refreshed with a record that a correction replaced while earlier refreshes awaited. In the `remoteMayHoldOlderVersion` branch (`:163-166`), `uploadAgain` runs with no re-read first. It PUTs the phone's current PDF to the old path. If the correction has already confirmed its own file and deleted the old path, the PUT leaves an untracked file in OneDrive under the old name. The `.missing` branch checks the record before uploading (`:176`) but has the same window while its PUT is in flight.
   - This is not an R1 case: nothing is reported stored, and the record is not saved (`:185-187`).
   - It contradicts the doc comment at `:159` ("an older copy neither uploads nor deletes anything") and the handoff note "Round 3, same root cause".
   - It is the same family as #30 item 1, and serialising library writes per receipt closes both. Add it to #30, rather than fixing it here.

   Cite: Resolution (round 3) S-R3-1; #30.

### Nits
- **`_2` on a rename back is not tied to a race.** The test reaches it sequentially: correct "Lana" → "Lana a karabiny" while the delete of `Lana.pdf` cannot run, then correct back. Any user who is offline or signed out and reverts a typo gets `…_Lana_2.pdf`. After the pending delete runs, that file is the only one left, so the suffix stays for good, visible in OneDrive. This is cosmetic, it is the remedy the Resolution offered, and the operator may accept it. If not, a line in #30 (for example, take the clean name back once its delete has run) would track it. Cite: Resolution (round 3) S-R3-1.
- The Commit log omits `b7c4637` (round-2 scope, handoff-only). Cite: B2.

### Labels and PR
- The label is already `status:ready-for-uat` (from round 2) and stays.
- Feature freeze: the PR stays a draft and its body is unchanged.

## UAT

(after review)
