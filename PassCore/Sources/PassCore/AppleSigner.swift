#if canImport(Security)
import Foundation
import Security

/// A Pass Type ID certificate plus its private key, loaded from a .p12 file.
public struct SigningIdentity: PassSigner {
    public let certificateDER: Data
    public let info: CertificateInfo
    private let privateKey: SecKey

    public enum IdentityError: Error, LocalizedError {
        case wrongPassword
        case noIdentity
        case importFailed(OSStatus)
        case signingFailed(String)

        public var errorDescription: String? {
            switch self {
            case .wrongPassword: return "Wrong password for that .p12 file."
            case .noIdentity: return "That .p12 has no private key in it. Export the certificate together with its key."
            case .importFailed(let status): return "Couldn't read the .p12 file (error \(status))."
            case .signingFailed(let reason): return "Signing failed: \(reason)"
            }
        }
    }

    public init(p12: Data, password: String) throws {
        var items: CFArray?
        let options = [kSecImportExportPassphrase as String: password] as CFDictionary
        let status = SecPKCS12Import(p12 as CFData, options, &items)
        guard status != errSecAuthFailed else { throw IdentityError.wrongPassword }
        guard status == errSecSuccess else { throw IdentityError.importFailed(status) }
        guard let first = (items as? [[String: Any]])?.first,
              let identityValue = first[kSecImportItemIdentity as String] else {
            throw IdentityError.noIdentity
        }
        let identity = identityValue as! SecIdentity

        var certificate: SecCertificate?
        var key: SecKey?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate,
              SecIdentityCopyPrivateKey(identity, &key) == errSecSuccess, let key else {
            throw IdentityError.noIdentity
        }
        certificateDER = SecCertificateCopyData(certificate) as Data
        info = try CertificateInfo(der: certificateDER)
        privateKey = key
    }

    public func sign(_ message: Data) throws -> Data {
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            privateKey, .rsaSignatureMessagePKCS1v15SHA256, message as CFData, &error
        ) else {
            let reason = error.map { String(describing: $0.takeRetainedValue()) } ?? "unknown"
            throw IdentityError.signingFailed(reason)
        }
        return signature as Data
    }
}
#endif
