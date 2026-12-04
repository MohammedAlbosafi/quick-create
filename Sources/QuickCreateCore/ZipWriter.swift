import Foundation

/// Minimal ZIP writer (stored entries, no compression) — enough to build valid
/// Office Open XML packages without any third-party library.
public struct ZipWriter {
    private struct Entry {
        let name: [UInt8]
        let data: Data
        let crc: UInt32
        let offset: UInt32
    }

    private var body = Data()
    private var entries: [Entry] = []
    private let dosTime: UInt16
    private let dosDate: UInt16

    public init(date: Date = Date()) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = max(1980, c.year ?? 1980)
        dosTime = UInt16(((c.hour ?? 0) << 11) | ((c.minute ?? 0) << 5) | ((c.second ?? 0) / 2))
        dosDate = UInt16(((year - 1980) << 9) | ((c.month ?? 1) << 5) | (c.day ?? 1))
    }

    public mutating func add(_ path: String, _ string: String) {
        add(path, Data(string.utf8))
    }

    public mutating func add(_ path: String, _ data: Data) {
        let name = Array(path.utf8)
        let crc = CRC32.checksum(data)
        let offset = UInt32(body.count)
        body.appendLE(UInt32(0x04034b50))
        body.appendLE(UInt16(20))          // version needed
        body.appendLE(UInt16(0x0800))      // flags: UTF-8 names
        body.appendLE(UInt16(0))           // method: stored
        body.appendLE(dosTime)
        body.appendLE(dosDate)
        body.appendLE(crc)
        body.appendLE(UInt32(data.count))  // compressed size
        body.appendLE(UInt32(data.count))  // uncompressed size
        body.appendLE(UInt16(name.count))
        body.appendLE(UInt16(0))           // extra length
        body.append(contentsOf: name)
        body.append(data)
        entries.append(Entry(name: name, data: data, crc: crc, offset: offset))
    }

    public func finalize() -> Data {
        var out = body
        let cdStart = UInt32(out.count)
        for e in entries {
            out.appendLE(UInt32(0x02014b50))
            out.appendLE(UInt16(20))       // version made by
            out.appendLE(UInt16(20))       // version needed
            out.appendLE(UInt16(0x0800))
            out.appendLE(UInt16(0))
            out.appendLE(dosTime)
            out.appendLE(dosDate)
            out.appendLE(e.crc)
            out.appendLE(UInt32(e.data.count))
            out.appendLE(UInt32(e.data.count))
            out.appendLE(UInt16(e.name.count))
            out.appendLE(UInt16(0))        // extra
            out.appendLE(UInt16(0))        // comment
            out.appendLE(UInt16(0))        // disk
            out.appendLE(UInt16(0))        // internal attrs
            out.appendLE(UInt32(0))        // external attrs
            out.appendLE(e.offset)
            out.append(contentsOf: e.name)
        }
        let cdSize = UInt32(out.count) - cdStart
        out.appendLE(UInt32(0x06054b50))
        out.appendLE(UInt16(0))
        out.appendLE(UInt16(0))
        out.appendLE(UInt16(entries.count))
        out.appendLE(UInt16(entries.count))
        out.appendLE(cdSize)
        out.appendLE(cdStart)
        out.appendLE(UInt16(0))
        return out
    }
}

public enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    public static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data { crc = table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}

extension Data {
    mutating func appendLE(_ v: UInt16) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func appendLE(_ v: UInt32) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
}
