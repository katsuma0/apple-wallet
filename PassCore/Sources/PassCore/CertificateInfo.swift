import Foundation

/// The bits of an X.509 certificate the app cares about, pulled straight out of the DER.
public struct CertificateInfo: Sendable, Equatable {
    public let issuerRaw: Data
    public let subjectRaw: Data
    public let serialRaw: Data
    public let commonName: String?
    /// For a Pass Type ID certificate this is your pass type identifier (pass.com.you.thing).
    public let userID: String?
    /// For a Pass Type ID certificate this is your Team ID.
    public let organizationalUnit: String?
    public let notAfter: Date?

    public enum CertificateError: Error, LocalizedError {
        case malformed

        public var errorDescription: String? { "That file isn't a certificate this app can read." }
    }

    public init(der: Data) throws {
        let certificate = try DER.parse(der)
        guard certificate.tag == 0x30, let tbs = certificate.children.first, tbs.tag == 0x30 else {
            throw CertificateError.malformed
        }
        var fields = tbs.children
        if fields.first?.tag == 0xA0 { fields.removeFirst() }
        // serial, signature algorithm, issuer, validity, subject
        guard fields.count >= 5, fields[0].tag == 0x02, fields[2].tag == 0x30, fields[4].tag == 0x30 else {
            throw CertificateError.malformed
        }
        serialRaw = fields[0].raw
        issuerRaw = fields[2].raw
        subjectRaw = fields[4].raw

        let validity = fields[3].children
        notAfter = validity.count == 2 ? CertificateInfo.parseTime(validity[1]) : nil

        var names: [String: String] = [:]
        for set in fields[4].children {
            for attribute in set.children {
                let pair = attribute.children
                guard pair.count == 2, pair[0].tag == 0x06 else { continue }
                let text = String(data: pair[1].content, encoding: .utf8)
                    ?? String(data: pair[1].content, encoding: .isoLatin1)
                names[Hashing.hex(pair[0].content)] = text
            }
        }
        commonName = names["550403"]
        organizationalUnit = names["55040b"]
        userID = names["0992268993f22c640101"]
    }

    private static func parseTime(_ element: DER.Element) -> Date? {
        guard let text = String(data: element.content, encoding: .ascii) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = element.tag == 0x17 ? "yyMMddHHmmss'Z'" : "yyyyMMddHHmmss'Z'"
        return formatter.date(from: text)
    }
}
