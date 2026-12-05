import Foundation

/// Just enough ASN.1 DER to write a CMS signature and read a certificate's subject.
public enum DER {
    public struct Element {
        public let tag: UInt8
        public let content: Data
        public let raw: Data

        public var children: [Element] { (try? DER.parseAll(content)) ?? [] }
    }

    public enum ParseError: Error { case truncated, unsupportedLength }

    // MARK: Writing

    public static func tlv(_ tag: UInt8, _ content: Data) -> Data {
        var out = Data([tag])
        let count = content.count
        if count < 0x80 {
            out.append(UInt8(count))
        } else {
            var lengthBytes: [UInt8] = []
            var remaining = count
            while remaining > 0 {
                lengthBytes.insert(UInt8(remaining & 0xff), at: 0)
                remaining >>= 8
            }
            out.append(0x80 | UInt8(lengthBytes.count))
            out.append(contentsOf: lengthBytes)
        }
        out.append(content)
        return out
    }

    public static func sequence(_ parts: [Data]) -> Data { tlv(0x30, join(parts)) }

    /// SET OF needs its members sorted by encoding to be valid DER.
    public static func setOf(_ parts: [Data]) -> Data {
        tlv(0x31, join(parts.sorted { $0.lexicographicallyPrecedes($1) }))
    }

    public static func octetString(_ data: Data) -> Data { tlv(0x04, data) }
    public static let null = Data([0x05, 0x00])

    public static func smallInteger(_ value: UInt8) -> Data { tlv(0x02, Data([value])) }

    public static func oid(_ dotted: String) -> Data {
        let parts = dotted.split(separator: ".").compactMap { UInt64($0) }
        precondition(parts.count >= 2, "bad OID")
        var body = Data([UInt8(parts[0] * 40 + parts[1])])
        for part in parts.dropFirst(2) {
            var chunk: [UInt8] = [UInt8(part & 0x7f)]
            var rest = part >> 7
            while rest > 0 {
                chunk.insert(UInt8(rest & 0x7f) | 0x80, at: 0)
                rest >>= 7
            }
            body.append(contentsOf: chunk)
        }
        return tlv(0x06, body)
    }

    public static func utcTime(_ date: Date) -> Data {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyMMddHHmmss'Z'"
        return tlv(0x17, Data(formatter.string(from: date).utf8))
    }

    static func join(_ parts: [Data]) -> Data {
        var out = Data()
        for part in parts { out.append(part) }
        return out
    }

    // MARK: Reading

    public static func parse(_ data: Data) throws -> Element {
        let bytes = [UInt8](data)
        let (element, _) = try parse(bytes, at: 0)
        return element
    }

    public static func parseAll(_ data: Data) throws -> [Element] {
        let bytes = [UInt8](data)
        var offset = 0
        var out: [Element] = []
        while offset < bytes.count {
            let (element, next) = try parse(bytes, at: offset)
            out.append(element)
            offset = next
        }
        return out
    }

    private static func parse(_ bytes: [UInt8], at start: Int) throws -> (Element, Int) {
        guard start + 2 <= bytes.count else { throw ParseError.truncated }
        let tag = bytes[start]
        var offset = start + 1
        var length = Int(bytes[offset])
        offset += 1
        if length & 0x80 != 0 {
            let count = length & 0x7f
            guard count >= 1, count <= 4 else { throw ParseError.unsupportedLength }
            guard offset + count <= bytes.count else { throw ParseError.truncated }
            length = 0
            for i in 0..<count { length = (length << 8) | Int(bytes[offset + i]) }
            offset += count
        }
        guard length >= 0, offset + length <= bytes.count else { throw ParseError.truncated }
        let content = Data(bytes[offset..<(offset + length)])
        let raw = Data(bytes[start..<(offset + length)])
        return (Element(tag: tag, content: content, raw: raw), offset + length)
    }
}
