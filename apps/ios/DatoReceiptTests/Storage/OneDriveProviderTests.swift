import CryptoKit
import XCTest
@testable import DatoReceipt

/// OneDrive over a fake Microsoft cloud: sign-in with PKCE, Graph uploads,
/// token refresh, deletes and sign-out. The real service is checked on the
/// operator's phone (acceptance 1–3, 5).
@MainActor
final class OneDriveProviderTests: XCTestCase {
  private struct Subject {
    let provider: OneDriveProvider
    let cloud: FakeMicrosoftCloud
    let tokenStore: FakeTokenStore
    let webSignIn: FakeWebSignIn
  }

  private let configuration = OneDriveConfiguration(
    clientId: "client-1",
    tenant: "tenant-1",
    redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"
  )
  private let file = RemoteFile(
    folder: ["Účtenky", "2026", "12"],
    name: "2026-12-05_18-21_Kava.pdf",
    providerId: .oneDrive
  )

  private func makeSubject(
    tokenStore: FakeTokenStore = FakeTokenStore(),
    cloud: FakeMicrosoftCloud = FakeMicrosoftCloud(),
    now: @escaping @MainActor () -> Date = { Date() }
  ) -> Subject {
    let webSignIn = FakeWebSignIn()
    let signIn = MicrosoftSignIn(
      configuration: configuration,
      transport: cloud,
      tokenStore: tokenStore,
      webSignIn: webSignIn,
      now: now
    )
    return Subject(
      provider: OneDriveProvider(signIn: signIn, transport: cloud),
      cloud: cloud,
      tokenStore: tokenStore,
      webSignIn: webSignIn
    )
  }

  private func signedIn() async throws -> Subject {
    let subject = makeSubject()
    try await subject.provider.signIn()
    return subject
  }

  func testOneDriveKeepsTheContract() async throws {
    let subject = try await signedIn()

    try await StorageProviderContract.checkStoring(with: subject.provider)
    await StorageProviderContract.checkSigningOut(of: subject.provider)
  }

  func testOneDriveConfirmsStorageNeedsSignInAndDeletes() {
    let provider = makeSubject().provider

    XCTAssertEqual(provider.capabilities, [.needsSignIn, .confirmsStorage, .deletes])
    XCTAssertFalse(provider.isReady)
  }

  func testSignInUsesTheAuthorityTheClientAndPKCE() async throws {
    let subject = makeSubject()

    try await subject.provider.signIn()

    let url = try XCTUnwrap(subject.webSignIn.authorizationURLs.first)
    let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
    let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    XCTAssertEqual(components.host, "login.microsoftonline.com")
    XCTAssertEqual(components.path, "/tenant-1/oauth2/v2.0/authorize")
    XCTAssertEqual(query["client_id"], "client-1")
    XCTAssertEqual(query["response_type"], "code")
    XCTAssertEqual(query["redirect_uri"], "msauth.com.zajdasoft.dato.receipt://auth")
    XCTAssertEqual(query["code_challenge_method"], "S256")
    XCTAssertEqual(Set((query["scope"] ?? "").split(separator: " ").map(String.init)), ["offline_access", "Files.ReadWrite", "User.Read"])
    XCTAssertEqual(subject.webSignIn.callbackSchemes, ["msauth.com.zajdasoft.dato.receipt"])

    let redeemed = try XCTUnwrap(subject.cloud.tokenRequests.first)
    let verifier = try XCTUnwrap(redeemed["code_verifier"])
    XCTAssertEqual(Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))), query["code_challenge"])
    XCTAssertEqual(redeemed["client_id"], "client-1")
    XCTAssertEqual(redeemed["redirect_uri"], "msauth.com.zajdasoft.dato.receipt://auth")

    XCTAssertTrue(subject.provider.isReady)
    XCTAssertEqual(subject.provider.account, "jana@firma.cz")
    XCTAssertEqual(subject.tokenStore.tokens?.refreshToken, FakeMicrosoftCloud.refreshToken)
  }

  func testTheLiveConfigurationIsTheZajdasoftAppRegistration() {
    let live = OneDriveConfiguration.live

    XCTAssertEqual(live.clientId, "05d7942e-1458-4fca-8621-1b65fe80b9be")
    XCTAssertEqual(live.tenant, "e54ff749-ad04-453e-9727-638b538fef75")
    XCTAssertEqual(live.redirectURI, "msauth.com.zajdasoft.dato.receipt://auth")
  }

  func testACancelledSignInLeavesTheProviderSignedOut() async {
    let subject = makeSubject()
    subject.webSignIn.answer = .cancelled

    do {
      try await subject.provider.signIn()
      XCTFail("sign-in should have thrown")
    } catch {
      XCTAssertEqual(error as? StorageSignInError, .cancelled)
    }
    XCTAssertFalse(subject.provider.isReady)
    XCTAssertNil(subject.tokenStore.tokens)
  }

  func testAnAnswerForAnotherSignInIsRefused() async {
    let subject = makeSubject()
    subject.webSignIn.answer = .wrongState

    try? await subject.provider.signIn()

    XCTAssertFalse(subject.provider.isReady)
    XCTAssertTrue(subject.cloud.tokenRequests.isEmpty)
  }

  func testTheSignInSurvivesARestart() async throws {
    let tokenStore = FakeTokenStore()
    let cloud = FakeMicrosoftCloud()
    try await makeSubject(tokenStore: tokenStore, cloud: cloud).provider.signIn()

    let reopened = makeSubject(tokenStore: tokenStore, cloud: cloud).provider

    XCTAssertTrue(reopened.isReady)
    XCTAssertEqual(reopened.account, "jana@firma.cz")
  }

  /// Acceptance 1: `Účtenky/<year>/<month>/<name>.pdf`, path segments URL-encoded; a 2xx with the item is "stored".
  func testUploadPutsTheFileUnderItsEncodedPathAndConfirmsIt() async throws {
    let subject = try await signedIn()

    let result = try await subject.provider.upload(Data("%PDF-1".utf8), to: file)

    XCTAssertEqual(result.outcome, .stored)
    let stored = try XCTUnwrap(subject.cloud.files["Účtenky/2026/12/2026-12-05_18-21_Kava.pdf"])
    XCTAssertEqual(stored.data, Data("%PDF-1".utf8))
    XCTAssertEqual(result.reference, stored.id)
    XCTAssertTrue(
      subject.cloud.graphCalls.contains(
        "PUT https://graph.microsoft.com/v1.0/me/drive/root:/%C3%9A%C4%8Dtenky/2026/12/2026-12-05_18-21_Kava.pdf:/content"
      ),
      "\(subject.cloud.graphCalls)"
    )
  }

  func testAnExpiredAccessTokenIsRefreshedAndTheRequestRetried() async throws {
    let subject = try await signedIn()
    subject.cloud.acceptedAccessTokens = []

    let result = try await subject.provider.upload(Data("%PDF".utf8), to: file)

    XCTAssertEqual(result.outcome, .stored)
    XCTAssertEqual(subject.cloud.tokenRequests.map { $0["grant_type"] }, ["authorization_code", "refresh_token"])
    XCTAssertEqual(subject.cloud.graphCalls.filter { $0.hasPrefix("PUT") }.count, 2)
    XCTAssertTrue(subject.provider.isReady)
  }

  func testAnAccessTokenPastItsTimeIsRefreshedBeforeTheRequest() async throws {
    let tokenStore = FakeTokenStore()
    tokenStore.tokens = StoredTokens(
      accessToken: "old",
      refreshToken: FakeMicrosoftCloud.refreshToken,
      expiresAt: Date(timeIntervalSince1970: 0),
      account: "jana@firma.cz"
    )
    let subject = makeSubject(tokenStore: tokenStore)

    _ = try await subject.provider.upload(Data("%PDF".utf8), to: file)

    XCTAssertEqual(subject.cloud.tokenRequests.map { $0["grant_type"] }, ["refresh_token"])
    XCTAssertEqual(subject.cloud.graphCalls.filter { $0.hasPrefix("PUT") }.count, 1)
    XCTAssertNotEqual(tokenStore.tokens?.accessToken, "old")
  }

  func testARevokedSignInSignsOutAndKeepsTheReceiptWaiting() async throws {
    let subject = try await signedIn()
    subject.cloud.acceptedAccessTokens = []
    subject.cloud.refreshTokenIsValid = false

    do {
      _ = try await subject.provider.upload(Data("%PDF".utf8), to: file)
      XCTFail("upload should have thrown")
    } catch {
      XCTAssertFalse(subject.provider.isReady)
      XCTAssertNil(subject.tokenStore.tokens)
    }
  }

  func testAConflictLeavesTheUploadWaitingInsteadOfConfirmed() async throws {
    let subject = try await signedIn()
    subject.cloud.nextUploadStatus = 409

    let result = try await subject.provider.upload(Data("%PDF".utf8), to: file)

    XCTAssertEqual(result.outcome, .pending)
    XCTAssertNil(subject.cloud.files["Účtenky/2026/12/2026-12-05_18-21_Kava.pdf"])
  }

  func testOfflineUploadsThrowAndStatusWaits() async throws {
    let subject = try await signedIn()
    subject.cloud.online = false

    do {
      _ = try await subject.provider.upload(Data("%PDF".utf8), to: file)
      XCTFail("upload should have thrown")
    } catch {
      let status = await subject.provider.status(of: file)
      XCTAssertEqual(status, .pending)
      XCTAssertTrue(subject.provider.isReady, "being offline is no reason to sign out")
    }
  }

  func testAFileAboveFourMegabytesGoesThroughAnUploadSession() async throws {
    let subject = try await signedIn()
    let pdf = Data((0..<(OneDriveProvider.simpleUploadLimit + 700_000)).map { UInt8($0 % 251) })

    let result = try await subject.provider.upload(pdf, to: file)

    XCTAssertEqual(result.outcome, .stored)
    XCTAssertEqual(subject.cloud.files["Účtenky/2026/12/2026-12-05_18-21_Kava.pdf"]?.data, pdf)
    let calls = subject.cloud.graphCalls
    XCTAssertTrue(calls.contains { $0.hasSuffix(":/createUploadSession") }, "\(calls)")
    XCTAssertGreaterThan(calls.filter { $0.contains(FakeMicrosoftCloud.uploadHost) }.count, 1)
    XCTAssertFalse(calls.contains { $0.hasSuffix(":/content") })
  }

  /// Round 3 / R1: a file at the path that this version did not upload (another
  /// phone, a reinstall, an upload whose answer was lost) is not a confirmation.
  func testAFileThisVersionDidNotUploadIsNotTakenAsStored() async throws {
    let subject = try await signedIn()
    subject.cloud.store(Data("%PDF-elsewhere".utf8), at: "Účtenky/2026/12/2026-12-05_18-21_Kava.pdf")

    let unknown = await subject.provider.status(of: file)
    XCTAssertEqual(unknown, .missing)
    var otherItem = file
    otherItem.reference = "item-elsewhere"
    let other = await subject.provider.status(of: otherItem)
    XCTAssertEqual(other, .missing)

    var uploaded = file
    uploaded.reference = try await subject.provider.upload(Data("%PDF-1".utf8), to: file).reference
    let own = await subject.provider.status(of: uploaded)
    XCTAssertEqual(own, .stored)
  }

  func testDeleteUsesTheItemIdWhenKnownAndThePathOtherwise() async throws {
    let subject = try await signedIn()
    var uploaded = file
    uploaded.reference = try await subject.provider.upload(Data("%PDF".utf8), to: file).reference

    try await subject.provider.delete(uploaded)
    _ = try await subject.provider.upload(Data("%PDF".utf8), to: file)
    try await subject.provider.delete(file)

    let deletes = subject.cloud.graphCalls.filter { $0.hasPrefix("DELETE") }
    XCTAssertEqual(deletes.count, 2)
    XCTAssertTrue(deletes[0].contains("/me/drive/items/"), deletes[0])
    XCTAssertTrue(deletes[1].contains("/me/drive/root:/%C3%9A%C4%8Dtenky/"), deletes[1])
    XCTAssertTrue(subject.cloud.files.isEmpty)
  }

  /// Acceptance 5: Odhlásit removes the tokens from the keychain.
  func testSigningOutRemovesTheTokens() async throws {
    let subject = try await signedIn()

    await subject.provider.signOut()

    XCTAssertNil(subject.tokenStore.tokens)
    XCTAssertEqual(subject.tokenStore.clears, 1)
    XCTAssertFalse(subject.provider.isReady)
    XCTAssertNil(subject.provider.account)
  }

  /// Acceptance 9: Odhlásit while a token refresh is in flight is final; the
  /// refresh's answer does not put tokens back into the keychain.
  func testSigningOutDuringATokenRefreshLeavesNoTokens() async throws {
    let subject = try await signedIn()
    subject.cloud.acceptedAccessTokens = []
    subject.cloud.holdsTokenRequests = true
    let upload = Task { try await subject.provider.upload(Data("pdf".utf8), to: file) }
    for _ in 0..<1_000 where subject.cloud.heldTokenRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(subject.cloud.heldTokenRequests.count, 1, "the refresh should be in flight")

    await subject.provider.signOut()
    subject.cloud.releaseTokenRequests()
    _ = try? await upload.value

    XCTAssertNil(subject.tokenStore.tokens)
    XCTAssertFalse(subject.provider.isReady)
    XCTAssertNil(subject.provider.account)
    XCTAssertTrue(subject.cloud.files.isEmpty)
  }

  /// Round 2: a refresh refused after the user signed out and in again does
  /// not sign the new session out.
  func testARefusalOfAnOldRefreshLeavesANewSignInAlone() async throws {
    let cloud = FakeMicrosoftCloud()
    let tokenStore = FakeTokenStore()
    let signIn = MicrosoftSignIn(configuration: configuration, transport: cloud, tokenStore: tokenStore, webSignIn: FakeWebSignIn())
    try await signIn.signIn()
    cloud.holdsTokenRequests = true
    cloud.refreshTokenIsValid = false
    let stale = Task { try await signIn.accessToken(refresh: true) }
    for _ in 0..<1_000 where cloud.heldTokenRequests.isEmpty {
      await Task.yield()
    }
    XCTAssertEqual(cloud.heldTokenRequests.count, 1, "the refresh should be in flight")

    signIn.signOut()
    try await signIn.signIn()
    cloud.releaseTokenRequests()
    _ = try? await stale.value

    XCTAssertTrue(signIn.isSignedIn)
    XCTAssertNotNil(tokenStore.tokens)
  }

  /// Round 2: an old refresh ending after a sign-out and a new sign-in does not
  /// forget the new session's refresh in flight, so callers keep sharing it.
  func testAnOldRefreshEndingDoesNotForgetTheNewOne() async throws {
    let cloud = FakeMicrosoftCloud()
    let signIn = MicrosoftSignIn(configuration: configuration, transport: cloud, tokenStore: FakeTokenStore(), webSignIn: FakeWebSignIn())
    try await signIn.signIn()
    cloud.holdsTokenRequests = true
    let old = Task { try await signIn.accessToken(refresh: true) }
    for _ in 0..<1_000 where cloud.heldTokenRequests.isEmpty {
      await Task.yield()
    }
    signIn.signOut()
    try await signIn.signIn()
    let new = Task { try await signIn.accessToken(refresh: true) }
    for _ in 0..<1_000 where cloud.heldTokenRequests.count < 2 {
      await Task.yield()
    }
    XCTAssertEqual(cloud.heldTokenRequests.count, 2, "both refreshes should be in flight")

    cloud.releaseOldestTokenRequest()
    _ = try? await old.value
    let joining = Task { try await signIn.accessToken(refresh: true) }
    for _ in 0..<100 {
      await Task.yield()
    }

    XCTAssertEqual(cloud.heldTokenRequests.count, 1, "the third caller should join the new refresh")
    cloud.releaseTokenRequests()
    let first = try await new.value
    let second = try await joining.value
    XCTAssertEqual(first, second)
  }

  private static func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
