import Foundation

/// Writes a zip with stored (uncompressed) entries. PNGs don't shrink anyway and Wallet reads this fine.
public enum ZipWriter {
    public static func archive(_ files: [(name: String, data: Data)]) -> Data {
        var body = Data()
        var directory = Data()

        for file in files {
            let name = Data(file.name.utf8)
            let crc = crc32(file.data)
            let size = UInt32(file.data.count)
            let offset = UInt32(body.count)

            var shared = Data()
            shared.append(le16(20))          // version needed
            shared.append(le16(0x0800))      // UTF-8 names
            shared.append(le16(0))           // stored
            shared.append(le16(0))           // time
            shared.append(le16(0x5821))      // date: 2024-01-01
            shared.append(le32(crc))
            shared.append(le32(size))
            shared.append(le32(size))
            shared.append(le16(UInt16(name.count)))
            shared.append(le16(0))           // extra length

            body.append(le32(0x04034b50))
            body.append(shared)
            body.append(name)
            body.append(file.data)

            directory.append(le32(0x02014b50))
            directory.append(le16(20))       // version made by
            directory.append(shared)
            directory.append(le16(0))        // comment length
            directory.append(le16(0))        // disk number
            directory.append(le16(0))        // internal attributes
            directory.append(le32(0))        // external attributes
            directory.append(le32(offset))
            directory.append(name)
        }

        var out = body
        out.append(directory)
        out.append(le32(0x06054b50))
        out.append(le16(0))
        out.append(le16(0))
        out.append(le16(UInt16(files.count)))
        out.append(le16(UInt16(files.count)))
        out.append(le32(UInt32(directory.count)))
        out.append(le32(UInt32(body.count)))
        out.append(le16(0))
        return out
    }

    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8)
        }
        return crc ^ 0xffffffff
    }

    private static let table: [UInt32] = (0..<256).map { index -> UInt32 in
        var c = UInt32(index)
        for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
        return c
    }

    private static func le16(_ value: UInt16) -> Data { Data([UInt8(value & 0xff), UInt8(value >> 8)]) }
    private static func le32(_ value: UInt32) -> Data {
        Data([UInt8(value & 0xff), UInt8((value >> 8) & 0xff), UInt8((value >> 16) & 0xff), UInt8(value >> 24)])
    }
}
