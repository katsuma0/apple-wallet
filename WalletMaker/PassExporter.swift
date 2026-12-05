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
        func add(_ name: String, files: [String: Data]? = nil, _ change: (inout [String: Any]) -> Void = { _ in }) {
            var json = baseJSON
            change(&json)
            variants.append((name, json, files ?? baseFiles))
        }
        /// Swaps all three artwork files for a test render of the original photo.
        func artwork(pixels: CGSize, opaque: Bool = false, wideColor: Bool = false) -> [String: Data] {
            var files = noArtwork(baseFiles)
            if let source = design.images[ImageSlot.background.rawValue],
               let data = PassImages.testRender(source, pixels: pixels, opaque: opaque, wideColor: wideColor) {
                files["artwork.png"] = data
                files["artwork@2x.png"] = data
                files["artwork@3x.png"] = data
            }
            return files
        }
        var renamed = noArtwork(baseFiles)
        for (name, data) in baseFiles where name.hasPrefix("artwork") {
            renamed[name.replacingOccurrences(of: "artwork", with: "extra")] = data
        }
        let full = CGSize(width: 1074, height: 1344)

        add("1 as built")
        add("2 no posterGeneric key") { $0["posterGeneric"] = nil }
        add("3 no artwork", files: noArtwork(baseFiles))
        add("4 artwork renamed extra.png", files: renamed)
        add("5 tiny artwork 36x45", files: artwork(pixels: CGSize(width: 36, height: 45)))
        add("6 artwork 358x448", files: artwork(pixels: CGSize(width: 358, height: 448)))
        add("7 full size, wide color", files: artwork(pixels: full, wideColor: true))
        add("8 full size, 8-bit", files: artwork(pixels: full))
        add("9 full size, 8-bit, no alpha", files: artwork(pixels: full, opaque: true))
        add("10 only artwork.png", files: baseFiles.filter { !$0.key.hasPrefix("artwork@") })
        add("11 sample fields in both") { $0["generic"] = sample; $0["posterGeneric"] = samplePoster }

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
        let sizes = baseFiles.keys.sorted().map { "\($0) \((baseFiles[$0]?.count ?? 0) / 1024)K" }.joined(separator: ", ")
        lines.append("Files: \(sizes)")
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
