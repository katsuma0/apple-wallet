import Foundation
import PassCore

/// Holds your Pass Type ID certificate and Apple's intermediate certificate.
@MainActor
final class CertificateStore: ObservableObject {
    @Published private(set) var identity: SigningIdentity?
    @Published private(set) var hasCustomIntermediate = false

    private static let p12Key = "signing.p12"
    private static let passwordKey = "signing.password"
    private static let appleURL = URL(string: "https://www.apple.com/certificateauthority/AppleWWDRCAG4.cer")!

    enum CertificateStoreError: LocalizedError {
        case notPassCertificate
        case intermediateDownloadFailed
        case intermediateMismatch

        var errorDescription: String? {
            switch self {
            case .notPassCertificate:
                return "That's not a Pass Type ID certificate. Make one at developer.apple.com under Certificates, then export it from Keychain Access as a .p12."
            case .intermediateDownloadFailed:
                return "Couldn't download Apple's WWDR certificate. Check your connection, or import the .cer yourself in Settings."
            case .intermediateMismatch:
                return "Your certificate was issued by a different Apple WWDR certificate than the one on this phone. Grab the matching .cer from apple.com/certificateauthority and import it in Settings."
            }
        }
    }

    init() {
        hasCustomIntermediate = FileManager.default.fileExists(atPath: customIntermediateURL.path)
        if let p12 = Keychain.get(Self.p12Key) {
            let password = Keychain.get(Self.passwordKey).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            identity = try? SigningIdentity(p12: p12, password: password)
        }
    }

    /// True when this copy of the app can produce a signed pass one way or another.
    var canSign: Bool { identity != nil || SigningService.isAvailable }

    var passTypeIdentifier: String? { identity?.info.userID }
    var teamIdentifier: String? { identity?.info.organizationalUnit }

    func importP12(_ data: Data, password: String) throws {
        let loaded = try SigningIdentity(p12: data, password: password)
        guard let passType = loaded.info.userID, passType.hasPrefix("pass."), loaded.info.organizationalUnit != nil else {
            throw CertificateStoreError.notPassCertificate
        }
        Keychain.set(data, for: Self.p12Key)
        Keychain.set(Data(password.utf8), for: Self.passwordKey)
        identity = loaded
    }

    func removeIdentity() {
        Keychain.remove(Self.p12Key)
        Keychain.remove(Self.passwordKey)
        identity = nil
    }

    func importIntermediate(_ data: Data) throws {
        let der = Self.derFromPEMIfNeeded(data)
        _ = try CertificateInfo(der: der)
        try der.write(to: customIntermediateURL, options: .atomic)
        hasCustomIntermediate = true
    }

    func removeCustomIntermediate() {
        try? FileManager.default.removeItem(at: customIntermediateURL)
        hasCustomIntermediate = false
    }

    /// Apple's WWDR certificate. Wallet needs it inside the signature, so it's fetched once and cached.
    func intermediate() async throws -> Data {
        let der: Data
        if let custom = try? Data(contentsOf: customIntermediateURL) {
            der = custom
        } else if let cached = try? Data(contentsOf: cachedIntermediateURL) {
            der = cached
        } else {
            guard let (data, response) = try? await URLSession.shared.data(from: Self.appleURL),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  (try? CertificateInfo(der: data)) != nil else {
                throw CertificateStoreError.intermediateDownloadFailed
            }
            try? data.write(to: cachedIntermediateURL, options: .atomic)
            der = data
        }
        if let identity, let info = try? CertificateInfo(der: der), info.subjectRaw != identity.info.issuerRaw {
            throw CertificateStoreError.intermediateMismatch
        }
        return der
    }

    private var supportFolder: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var cachedIntermediateURL: URL { supportFolder.appendingPathComponent("AppleWWDRCAG4.cer") }
    private var customIntermediateURL: URL { supportFolder.appendingPathComponent("CustomWWDR.cer") }

    private static func derFromPEMIfNeeded(_ data: Data) -> Data {
        guard let text = String(data: data, encoding: .utf8), text.contains("-----BEGIN CERTIFICATE-----") else {
            return data
        }
        let base64 = text
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") }
            .joined()
        return Data(base64Encoded: base64) ?? data
    }
}
