import Foundation

/// Turns a folder's worth of pass files into a signed .pkpass.
public enum PassPackager {
    public enum PackagingError: Error, LocalizedError {
        case missingIcon
        case missingPassJSON

        public var errorDescription: String? {
            switch self {
            case .missingIcon: return "Wallet refuses passes without an icon.png."
            case .missingPassJSON: return "The pass has no pass.json."
            }
        }
    }

    public static func manifest(for files: [String: Data]) throws -> Data {
        var hashes: [String: String] = [:]
        for (name, data) in files { hashes[name] = Hashing.hex(Hashing.sha1(data)) }
        return try JSONSerialization.data(withJSONObject: hashes, options: [.sortedKeys])
    }

    public static func package(
        files: [String: Data],
        certificateDER: Data,
        intermediateDER: Data,
        signer: PassSigner,
        signingDate: Date = Date()
    ) throws -> Data {
        guard files["pass.json"] != nil else { throw PackagingError.missingPassJSON }
        guard files["icon.png"] != nil else { throw PackagingError.missingIcon }

        let manifest = try manifest(for: files)
        let signature = try CMS.detachedSignature(
            over: manifest,
            certificateDER: certificateDER,
            intermediateDER: intermediateDER,
            signer: signer,
            signingDate: signingDate
        )
        return assemble(files: files, manifest: manifest, signature: signature)
    }

    /// Checks the files Wallet insists on before anything gets hashed or sent anywhere.
    public static func validate(_ files: [String: Data]) throws {
        guard files["pass.json"] != nil else { throw PackagingError.missingPassJSON }
        guard files["icon.png"] != nil else { throw PackagingError.missingIcon }
    }

    /// Zips the pass once a signature exists, wherever it came from: this device or a signing service.
    public static func assemble(files: [String: Data], manifest: Data, signature: Data) -> Data {
        var entries = files.sorted { $0.key < $1.key }.map { (name: $0.key, data: $0.value) }
        entries.append((name: "manifest.json", data: manifest))
        entries.append((name: "signature", data: signature))
        return ZipWriter.archive(entries)
    }
}
