import Foundation

/// The Microsoft Entra app registration OneDrive signs in through: a public
/// client (no secret), the authority's tenant, the redirect back to the app
/// and the permissions asked for. The values the app uses live in
/// `App/OneDriveConfiguration+Live.swift`.
struct OneDriveConfiguration: Sendable {
  /// What the app asks to do: read and write the user's files, read their
  /// name, and stay signed in (a refresh token).
  static let scopes = ["offline_access", "Files.ReadWrite", "User.Read"]

  let clientId: String
  /// A tenant id for one organisation's accounts, or `common` for work,
  /// school and personal Microsoft accounts (once the registration allows it).
  let tenant: String
  /// `msauth.<bundle id>://auth`, registered under the iOS platform of the app registration.
  let redirectURI: String

  /// `msauth.<bundle id>`: the scheme the sign-in sheet waits for.
  var callbackScheme: String {
    redirectURI.components(separatedBy: "://").first ?? redirectURI
  }

  var authorizeEndpoint: String {
    "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/authorize"
  }

  var tokenEndpoint: String {
    "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token"
  }
}
