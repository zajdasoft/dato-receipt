import Foundation

extension OneDriveConfiguration {
  /// The one place the app's Microsoft Entra registration is configured. A
  /// public client: the client id is not a secret. The authority is the
  /// Zajdasoft tenant while the registration allows only its accounts; switch
  /// `tenant` to `"common"` once it accepts work, school and personal accounts.
  static let live = OneDriveConfiguration(
    clientId: "05d7942e-1458-4fca-8621-1b65fe80b9be",
    tenant: "e54ff749-ad04-453e-9727-638b538fef75",
    redirectURI: "msauth.com.zajdasoft.dato.receipt://auth"
  )
}
