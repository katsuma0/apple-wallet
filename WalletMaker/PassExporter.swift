import Foundation
import PassKit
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

    /// Poster passes are new and Wallet won't say why it rejects one. This builds the same pass several
    /// slightly different ways and reports which versions Wallet accepts, which pins down the culprit.
    @MainActor
    static func diagnosePoster(_ design: PassDesign, certificates: CertificateStore) async -> String {
        guard let identity = certificates.identity,
              let passType = certificates.passTypeIdentifier,
              let team = certificates.teamIdentifier,
              let intermediate = try? await certificates.intermediate() else {
            return "Couldn't run the poster check without a certificate."
        }
        let baseJSON = PassJSON.dictionary(for: design, passTypeIdentifier: passType, teamIdentifier: team)
        let baseFiles = PassImages.files(for: design)
        let sample: [String: Any] = ["primaryFields": [["key": "p0", "label": "NAME", "value": "Test"]]]
        let samplePoster: [String: Any] = [
            "headerFields": [["key": "h0", "label": "NO", "value": "1"]],
            "primaryFields": [["key": "p0", "label": "NAME", "value": "Test"]]
        ]
        func noArtwork(_ files: [String: Data]) -> [String: Data] { files.filter { !$0.key.hasPrefix("artwork") } }

        typealias Variant = (name: String, json: [String: Any], files: [String: Data])
        var variants: [Variant] = []
        func add(_ name: String, files: [String: Data]? = nil, _ change: (inout [String: Any]) -> Void) {
            var json = baseJSON
            change(&json)
            variants.append((name, json, files ?? baseFiles))
        }
        add("1 as built") { _ in }
        add("2 no posterGeneric key") { $0["posterGeneric"] = nil }
        add("3 no generic key") { $0["generic"] = nil }
        add("4 sample fields in both") { $0["generic"] = sample; $0["posterGeneric"] = samplePoster }
        add("5 sample fields, poster only") { $0["generic"] = nil; $0["posterGeneric"] = samplePoster }
        add("6 as built, no artwork", files: noArtwork(baseFiles)) { _ in }
        add("7 sample fields, no artwork", files: noArtwork(baseFiles)) { $0["generic"] = sample; $0["posterGeneric"] = samplePoster }
        add("8 sample fields + style schemes") {
            $0["generic"] = sample
            $0["posterGeneric"] = samplePoster
            $0["preferredStyleSchemes"] = ["posterGeneric", "generic"]
        }
        add("9 sample fields, artwork 2x 3x only", files: baseFiles.filter { $0.key != "artwork.png" }) {
            $0["generic"] = sample
            $0["posterGeneric"] = samplePoster
        }
        add("10 sample fields + QR code") {
            $0["generic"] = sample
            $0["posterGeneric"] = samplePoster
            let code: [String: Any] = ["format": "PKBarcodeFormatQR", "message": "test", "messageEncoding": "iso-8859-1"]
            $0["barcodes"] = [code]
        }

        var lines = ["Poster check (send this to whoever built the app):"]
        for variant in variants {
            var files = variant.files
            var verdict = "FAIL"
            if let json = try? JSONSerialization.data(withJSONObject: variant.json, options: [.sortedKeys]) {
                files["pass.json"] = json
                if let data = try? PassPackager.package(
                    files: files, certificateDER: identity.certificateDER, intermediateDER: intermediate, signer: identity
                ), (try? PKPass(data: data)) != nil {
                    verdict = "OK"
                }
            }
            lines.append("\(variant.name): \(verdict)")
        }
        let names = baseFiles.keys.sorted().joined(separator: ", ")
        lines.append("Files: \(names)")
        return lines.joined(separator: "\n")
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
