import Foundation
import PassCore

/// Design in, signed .pkpass out.
enum PassExporter {
    enum ExportError: LocalizedError {
        case noCertificate

        var errorDescription: String? {
            "Import your Pass Type ID certificate in Settings first. Wallet only opens passes signed with one."
        }
    }

    @MainActor
    static func export(_ design: PassDesign, certificates: CertificateStore) async throws -> Data {
        guard let identity = certificates.identity,
              let passType = certificates.passTypeIdentifier,
              let team = certificates.teamIdentifier else {
            throw ExportError.noCertificate
        }
        let intermediate = try await certificates.intermediate()

        var files = PassImages.files(for: design)
        files["pass.json"] = try PassJSON.data(for: design, passTypeIdentifier: passType, teamIdentifier: team)

        return try PassPackager.package(
            files: files,
            certificateDER: identity.certificateDER,
            intermediateDER: intermediate,
            signer: identity
        )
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
