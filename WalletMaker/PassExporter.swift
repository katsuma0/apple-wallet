import Foundation
import PassKit
import PassCore

/// Design in, signed .pkpass out.
enum PassExporter {
    enum ExportError: LocalizedError {
        case noSigner

        var errorDescription: String? {
            "This copy of the app can't sign passes yet. Open Settings on the main screen to set it up."
        }
    }

    @MainActor
    static func export(_ design: PassDesign, certificates: CertificateStore) async throws -> Data {
        var files = PassImages.files(for: design)

        // Your own certificate wins. Otherwise the app's signing service does it.
        if let identity = certificates.identity,
           let passType = certificates.passTypeIdentifier,
           let team = certificates.teamIdentifier {
            let intermediate = try await certificates.intermediate()
            files["pass.json"] = try PassJSON.data(for: design, passTypeIdentifier: passType, teamIdentifier: team)
            return try PassPackager.package(
                files: files,
                certificateDER: identity.certificateDER,
                intermediateDER: intermediate,
                signer: identity
            )
        }

        guard SigningService.isAvailable else { throw ExportError.noSigner }
        let config = try await SigningService.config()
        files["pass.json"] = try PassJSON.data(
            for: design, passTypeIdentifier: config.passTypeIdentifier, teamIdentifier: config.teamIdentifier
        )
        try PassPackager.validate(files)
        let manifest = try PassPackager.manifest(for: files)
        let signature = try await SigningService.sign(manifest: manifest)
        return PassPackager.assemble(files: files, manifest: manifest, signature: signature)
    }

    /// Wallet's top-level message is vague. The real reason usually hides in the underlying errors, so dig them all out.
    static func describe(_ error: Error) -> String {
        var lines: [String] = []
        func add(_ text: String?) {
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, !lines.contains(text) else { return }
            lines.append(text)
        }

        var current: NSError? = error as NSError
        var depth = 0
        while let detail = current, depth < 6 {
            add(detail.localizedDescription)
            add(detail.localizedFailureReason)
            add(detail.localizedRecoverySuggestion)
            if detail.domain == PKPassKitErrorDomain, depth == 0 {
                switch detail.code {
                case 1: add("Code 1: Wallet didn't like something inside the pass.")
                case 3: add("Code 3: Wallet rejected the signature. Check the certificate in Settings.")
                default: add("Code \(detail.code).")
                }
            }
            for (key, value) in detail.userInfo where key != NSUnderlyingErrorKey && key != NSLocalizedDescriptionKey {
                if let text = value as? String { add("\(key): \(text)") }
            }
            current = detail.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }
        return lines.joined(separator: "\n\n")
    }

    static func temporaryFile(for data: Data, named name: String) throws -> URL {
        let safe = name.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(safe.isEmpty ? "Pass" : safe)
            .appendingPathExtension("pkpass")
        try data.write(to: url, options: .atomic)
        return url
    }
}
