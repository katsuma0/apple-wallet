import XCTest
@testable import PassCore

final class HashingTests: XCTestCase {
    func testSHA1Vectors() {
        XCTAssertEqual(Hashing.hex(Hashing.sha1(Data("abc".utf8))), "a9993e364706816aba3e25717850c26c9cd0d89d")
        XCTAssertEqual(Hashing.hex(Hashing.sha1(Data())), "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        let long = Data(repeating: 0x61, count: 1_000)
        XCTAssertEqual(Hashing.hex(Hashing.sha1(long)), "291e9a6c66994949b57ba5e650361e98fc36b1ba")
    }

    func testSHA256Vectors() {
        XCTAssertEqual(
            Hashing.hex(Hashing.sha256(Data("abc".utf8))),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertEqual(
            Hashing.hex(Hashing.sha256(Data())),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        let long = Data(repeating: 0x61, count: 1_000)
        XCTAssertEqual(
            Hashing.hex(Hashing.sha256(long)),
            "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"
        )
    }
}

final class DERTests: XCTestCase {
    func testOIDEncoding() {
        XCTAssertEqual(Hashing.hex(DER.oid("1.2.840.113549.1.7.2")), "06092a864886f70d010702")
        XCTAssertEqual(Hashing.hex(DER.oid("2.16.840.1.101.3.4.2.1")), "0609608648016503040201")
    }

    func testLongLengthRoundTrip() throws {
        let payload = Data(repeating: 7, count: 300)
        let encoded = DER.octetString(payload)
        XCTAssertEqual([UInt8](encoded.prefix(4)), [0x04, 0x82, 0x01, 0x2c])
        XCTAssertEqual(try DER.parse(encoded).content, payload)
    }

    func testSetOfSorts() {
        let set = DER.setOf([Data([0x04, 0x01, 0x09]), Data([0x02, 0x01, 0x01])])
        XCTAssertEqual([UInt8](set), [0x31, 0x06, 0x02, 0x01, 0x01, 0x04, 0x01, 0x09])
    }
}

final class BatchTests: XCTestCase {
    func testCSVHandlesQuotesAndBlankLines() {
        let text = "name,seat,note\r\n\"Tanaka, Ken\",A1,\"said \"\"hi\"\"\"\n\nSato,B2,\n"
        let parsed = CSV.records(text)
        XCTAssertEqual(parsed.headers, ["name", "seat", "note"])
        XCTAssertEqual(parsed.rows.count, 2)
        XCTAssertEqual(parsed.rows[0]["name"], "Tanaka, Ken")
        XCTAssertEqual(parsed.rows[0]["note"], "said \"hi\"")
        XCTAssertEqual(parsed.rows[1]["note"], "")
    }

    func testTabsWorkToo() {
        let parsed = CSV.records("name\tseat\nAoi\tC3")
        XCTAssertEqual(parsed.rows.first?["seat"], "C3")
    }

    func testFillSwapsTokensAndMakesANewPass() {
        var design = PassDesign()
        design.logoText = "Party for {Name}"
        design.primaryFields = [PassField(label: "SEAT", value: "{seat}")]
        design.barcode = PassBarcode(format: .qr, message: "TICKET-{seat}-{missing}")
        let filled = design.filled(with: ["name": "Aoi", "seat": "C3"])
        XCTAssertEqual(filled.logoText, "Party for Aoi")
        XCTAssertEqual(filled.primaryFields.first?.value, "C3")
        XCTAssertEqual(filled.barcode?.message, "TICKET-C3-{missing}")
        XCTAssertNotEqual(filled.serialNumber, design.serialNumber)
        XCTAssertNotEqual(filled.id, design.id)
    }
}

final class ZipTests: XCTestCase {
    func testCRC32() {
        XCTAssertEqual(ZipWriter.crc32(Data("123456789".utf8)), 0xCBF43926)
    }
}

final class PassJSONTests: XCTestCase {
    func testBasicShape() {
        var design = PassDesign()
        design.style = .boardingPass
        design.transitType = .train
        design.logoText = "Hello"
        design.barcode = PassBarcode(format: .code128, message: "12345", altText: "12345")
        design.primaryFields = [PassField(label: "FROM", value: "TYO"), PassField(label: "TO", value: "OSA")]
        var price = PassField(label: "PRICE", value: "1,250.5")
        price.kind = .currency
        price.currencyCode = "jpy"
        price.alignment = .right
        design.auxiliaryFields = [price]
        design.locations = [PassLocation(latitude: 35.68, longitude: 139.76, relevantText: "You're here")]
        design.nfc = PassNFC()

        let json = PassJSON.dictionary(for: design, passTypeIdentifier: "pass.com.test", teamIdentifier: "TEAM123456")
        XCTAssertEqual(json["formatVersion"] as? Int, 1)
        XCTAssertEqual(json["passTypeIdentifier"] as? String, "pass.com.test")
        XCTAssertEqual(json["backgroundColor"] as? String, "rgb(28, 28, 36)")
        XCTAssertNil(json["nfc"], "an empty NFC block must not be written")
        XCTAssertNil(json["generic"])

        let body = json["boardingPass"] as? [String: Any]
        XCTAssertEqual(body?["transitType"] as? String, "PKTransitTypeTrain")
        let primary = body?["primaryFields"] as? [[String: Any]]
        XCTAssertEqual(primary?.count, 2)
        XCTAssertEqual(primary?[1]["key"] as? String, "primary1")
        XCTAssertNil(body?["headerFields"])

        let aux = (body?["auxiliaryFields"] as? [[String: Any]])?.first
        XCTAssertEqual(aux?["value"] as? Double, 1250.5)
        XCTAssertEqual(aux?["currencyCode"] as? String, "JPY")
        XCTAssertEqual(aux?["textAlignment"] as? String, "PKTextAlignmentRight")

        let barcode = (json["barcodes"] as? [[String: Any]])?.first
        XCTAssertEqual(barcode?["format"] as? String, "PKBarcodeFormatCode128")
        XCTAssertEqual(barcode?["messageEncoding"] as? String, "iso-8859-1")
    }

    func testPosterAddsSecondStyleBlock() {
        var design = PassDesign()
        design.usesPosterLayout = true
        design.primaryFields = [PassField(label: "A", value: "1")]
        design.secondaryFields = (0..<5).map { PassField(label: "S\($0)", value: "v") }
        design.auxiliaryFields = (0..<3).map { PassField(label: "X\($0)", value: "v") }
        let json = PassJSON.dictionary(for: design, passTypeIdentifier: "p", teamIdentifier: "t")
        let poster = json["posterGeneric"] as? [String: Any]
        XCTAssertNotNil(json["generic"], "older iOS needs the fallback block")
        XCTAssertEqual((poster?["primaryFields"] as? [[String: Any]])?.count, 4)
        XCTAssertEqual((poster?["footerFields"] as? [[String: Any]])?.count, 2)
        XCTAssertTrue(design.imageSlots.contains(.background))
        XCTAssertEqual(json["footerBackgroundColor"] as? String, design.backgroundColor.cssString)
        design.footerColor = RGBColor(red: 1, green: 0, blue: 0)
        let tinted = PassJSON.dictionary(for: design, passTypeIdentifier: "p", teamIdentifier: "t")
        XCTAssertEqual(tinted["footerBackgroundColor"] as? String, "rgb(255, 0, 0)")

        design.style = .storeCard
        XCTAssertNil(PassJSON.dictionary(for: design, passTypeIdentifier: "p", teamIdentifier: "t")["posterGeneric"])
        XCTAssertFalse(design.imageSlots.contains(.background))
    }

    func testCanvasRoundTripsAndPicksTheBigSlot() throws {
        var design = PassDesign()
        XCTAssertNil(design.canvasSlot, "plain generic passes have no big image area")
        design.style = .storeCard
        XCTAssertEqual(design.canvasSlot, .strip)
        design.style = .generic
        design.usesPosterLayout = true
        XCTAssertEqual(design.canvasSlot, .background)

        var canvas = CanvasDesign()
        var layer = CanvasLayer(kind: .text)
        layer.rotation = -12
        layer.fontName = "Marker Felt"
        canvas.layers = [layer]
        design.canvases = ["background": canvas]
        let decoded = try JSONDecoder().decode(PassDesign.self, from: JSONEncoder().encode(design))
        XCTAssertEqual(decoded.canvases?["background"]?.layers.first?.rotation, -12)
    }

    func testOlderSavedDesignStillLoads() throws {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(PassDesign())) as! [String: Any]
        object.removeValue(forKey: "usesPosterLayout")
        object.removeValue(forKey: "canvases")
        object.removeValue(forKey: "footerColor")
        object.removeValue(forKey: "fadeIntoFooter")
        let decoded = try JSONDecoder().decode(PassDesign.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertFalse(decoded.isPoster)
    }

    func testCodabarKeepsACode128Fallback() {
        var design = PassDesign()
        design.barcode = PassBarcode(format: .codabar, message: "A12345B")
        let json = PassJSON.dictionary(for: design, passTypeIdentifier: "p", teamIdentifier: "t")
        let codes = json["barcodes"] as? [[String: Any]]
        XCTAssertEqual(codes?.map { $0["format"] as? String }, ["PKBarcodeFormatCodabar", "PKBarcodeFormatCode128"])
        XCTAssertEqual((json["barcode"] as? [String: Any])?["format"] as? String, "PKBarcodeFormatCode128")
    }

    func testFeaturedActionsCapAtTwoAndSkipBlanks() {
        var design = PassDesign()
        var actions = (0..<4).map { index -> FeaturedAction in
            var action = FeaturedAction()
            action.url = "https://example.com/\(index)"
            return action
        }
        actions[0].url = "  "
        design.featuredActions = actions
        let json = PassJSON.dictionary(for: design, passTypeIdentifier: "p", teamIdentifier: "t")
        let encoded = json["featuredActions"] as? [[String: Any]]
        XCTAssertEqual(encoded?.count, 2)
        XCTAssertEqual(encoded?.first?["url"] as? String, "https://example.com/1")
        XCTAssertEqual(encoded?.first?["type"] as? String, "shop")
    }

    func testUnicodeBarcodeSwitchesEncoding() {
        var design = PassDesign()
        design.barcode = PassBarcode(format: .qr, message: "こんにちは")
        let json = PassJSON.dictionary(for: design, passTypeIdentifier: "p", teamIdentifier: "t")
        XCTAssertEqual((json["barcodes"] as? [[String: Any]])?.first?["messageEncoding"] as? String, "utf-8")
    }

    func testDesignSurvivesCodableRoundTrip() throws {
        var design = PassDesign()
        design.images["icon"] = Data([1, 2, 3])
        design.expirationDate = Date(timeIntervalSince1970: 1_800_000_000)
        let decoded = try JSONDecoder().decode(PassDesign.self, from: JSONEncoder().encode(design))
        XCTAssertEqual(decoded, design)
    }
}

#if os(macOS) || os(Linux)
/// End to end: sign a pass with a throwaway certificate chain, then make OpenSSL and unzip agree it's legit.
final class SigningTests: XCTestCase {
    struct OpenSSLSigner: PassSigner {
        let keyPath: String
        let workDir: URL

        func sign(_ message: Data) throws -> Data {
            let input = workDir.appendingPathComponent("tosign.bin")
            let output = workDir.appendingPathComponent("sig.bin")
            try message.write(to: input)
            try run("openssl", ["dgst", "-sha256", "-sign", keyPath, "-out", output.path, input.path])
            return try Data(contentsOf: output)
        }
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "tool", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: "\(tool) \(arguments.joined(separator: " ")) failed: \(output)"
            ])
        }
        return output
    }

    func testSignedPassVerifies() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("passcore-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        func path(_ name: String) -> String { dir.appendingPathComponent(name).path }

        do {
            try Self.run("openssl", ["version"])
            try Self.run("unzip", ["-v"])
        } catch {
            throw XCTSkip("openssl or unzip not installed")
        }

        try Self.run("openssl", ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", path("ca.key"),
                                 "-out", path("ca.pem"), "-days", "2", "-subj", "/CN=Fake WWDR/O=Test"])
        try Self.run("openssl", ["req", "-newkey", "rsa:2048", "-nodes", "-keyout", path("leaf.key"),
                                 "-out", path("leaf.csr"),
                                 "-subj", "/UID=pass.com.test.card/CN=Pass Type ID: pass.com.test.card/OU=TEAM123456/O=Tester"])
        try Self.run("openssl", ["x509", "-req", "-in", path("leaf.csr"), "-CA", path("ca.pem"), "-CAkey", path("ca.key"),
                                 "-CAcreateserial", "-out", path("leaf.pem"), "-days", "1"])
        try Self.run("openssl", ["x509", "-in", path("leaf.pem"), "-outform", "DER", "-out", path("leaf.der")])
        try Self.run("openssl", ["x509", "-in", path("ca.pem"), "-outform", "DER", "-out", path("ca.der")])

        let leaf = try Data(contentsOf: URL(fileURLWithPath: path("leaf.der")))
        let ca = try Data(contentsOf: URL(fileURLWithPath: path("ca.der")))

        let info = try CertificateInfo(der: leaf)
        XCTAssertEqual(info.userID, "pass.com.test.card")
        XCTAssertEqual(info.organizationalUnit, "TEAM123456")
        XCTAssertEqual(info.commonName, "Pass Type ID: pass.com.test.card")
        XCTAssertEqual(info.issuerRaw, try CertificateInfo(der: ca).subjectRaw)
        XCTAssertNotEqual(info.subjectRaw, info.issuerRaw)
        let expiry = try XCTUnwrap(info.notAfter)
        XCTAssertGreaterThan(expiry, Date())
        XCTAssertLessThan(expiry, Date().addingTimeInterval(2 * 86_400))

        var design = PassDesign()
        design.barcode = PassBarcode(format: .qr, message: "hello")
        let files: [String: Data] = [
            "pass.json": try PassJSON.data(for: design, passTypeIdentifier: info.userID!, teamIdentifier: info.organizationalUnit!),
            "icon.png": Data((0..<5000).map { UInt8($0 % 251) }),
            "icon@2x.png": Data(repeating: 9, count: 70_000)
        ]
        let pkpass = try PassPackager.package(
            files: files, certificateDER: leaf, intermediateDER: ca,
            signer: OpenSSLSigner(keyPath: path("leaf.key"), workDir: dir)
        )
        try pkpass.write(to: URL(fileURLWithPath: path("test.pkpass")))

        try Self.run("unzip", ["-t", path("test.pkpass")])
        try Self.run("unzip", ["-o", "-q", path("test.pkpass"), "-d", path("out")])
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path("out/icon@2x.png"))), files["icon@2x.png"])

        let manifest = try JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: path("out/manifest.json")))
        ) as? [String: String]
        XCTAssertEqual(manifest?.count, 3)
        XCTAssertEqual(manifest?["icon.png"], Hashing.hex(Hashing.sha1(files["icon.png"]!)))

        let verified = try Self.run("openssl", [
            "cms", "-verify", "-binary", "-inform", "DER", "-in", path("out/signature"),
            "-content", path("out/manifest.json"), "-CAfile", path("ca.pem"), "-purpose", "any", "-out", path("verified.bin")
        ])
        XCTAssertTrue(verified.lowercased().contains("success"), verified)

        // Tamper with the manifest and the same signature has to fail.
        try Data("{}".utf8).write(to: URL(fileURLWithPath: path("bad.json")))
        XCTAssertThrowsError(try Self.run("openssl", [
            "cms", "-verify", "-binary", "-inform", "DER", "-in", path("out/signature"),
            "-content", path("bad.json"), "-CAfile", path("ca.pem"), "-purpose", "any", "-out", path("verified.bin")
        ]))
    }

    func testPackagerDemandsIcon() {
        struct Never: PassSigner { func sign(_ message: Data) throws -> Data { Data() } }
        XCTAssertThrowsError(try PassPackager.package(
            files: ["pass.json": Data("{}".utf8)], certificateDER: Data(), intermediateDER: Data(), signer: Never()
        ))
    }
}
#endif
