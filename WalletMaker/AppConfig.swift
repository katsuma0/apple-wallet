import Foundation

/// Settings you fill in once before shipping the app.
enum AppConfig {
    /// Your deployed signing service from the server folder, for example
    /// URL(string: "https://wallet-maker-signer.yourname.workers.dev").
    /// Leave it nil and only people who import their own certificate can add passes.
    static let signingServiceURL: URL? = nil

    /// Must match the APP_KEY secret on the signing service. Leave empty if you didn't set one.
    static let signingServiceKey = ""

    /// Shown in Settings. Point these at your own pages before you submit.
    static let privacyPolicyURL = URL(string: "https://example.com/privacy")!
    static let supportURL = URL(string: "https://example.com/support")!
}
