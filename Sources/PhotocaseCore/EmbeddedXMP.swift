import Foundation

/// Locate the XMP packet in the container. Skip image and movie payloads rather than searching them
/// for arbitrary XML (which could belong to a preview or another embedded file).
enum EmbeddedXMP {
    static func packet(in file: URL) throws -> Data? {
        var data = try Data(contentsOf: file, options: .mappedIfSafe)
        if data.starts(with: [0xFF, 0xD8]) {
            data = data.dropFirst(2)
            return try jpeg(&data)
        }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10]) {
            data = data.dropFirst(8)
            return try png(&data)
        }
        if data.starts(with: "RIFF".utf8), data.dropFirst(8).starts(with: "WEBP".utf8) {
            data = data.dropFirst(12)
            return try webP(&data)
        }
        if data.starts(with: "GIF89a".utf8) || data.starts(with: "GIF87a".utf8) {
            return try gif(&data)
        }
        if ["ftyp", "moov", "wide", "free", "mdat"].contains(
            String(decoding: data.dropFirst(4).prefix(4), as: UTF8.self))
        {
            return try movieOrHEIC(data)
        }
        return nil
    }

    private static func jpeg(_ data: inout Data) throws -> Data? {
        let header = Data("http://ns.adobe.com/xap/1.0/\0".utf8)
        while data.first == 0xFF {
            data = data.drop(while: { $0 == 0xFF })
            let marker = try data.integer(1)
            if marker == 0xDA || marker == 0xD9 { break }
            let length = try data.integer(2)
            let segment = try data.take(length - 2)
            if marker == 0xE1, segment.starts(with: header) { return segment.dropFirst(header.count) }
        }
        return nil
    }

    private static func png(_ data: inout Data) throws -> Data? {
        while !data.isEmpty {
            let length = try data.integer(4)
            let kind = try data.take(4)
            var chunk = try data.take(length)
            _ = try data.take(4)  // CRC
            guard kind == Data("iTXt".utf8), try chunk.cString() == "XML:com.adobe.xmp" else { continue }
            let compressed = try chunk.integer(1)
            _ = try chunk.take(1)  // Compression method
            _ = try chunk.cString()  // Language
            _ = try chunk.cString()  // Translated keyword
            if compressed == 0 { return chunk }
            if compressed == 1 {
                // PNG wraps raw DEFLATE in a zlib header and Adler-32 trailer.
                guard chunk.count > 6 else { throw UnexpectedContent() }
                return try (chunk.dropFirst(2).dropLast(4) as NSData).decompressed(using: .zlib) as Data
            }
        }
        return nil
    }

    private static func webP(_ data: inout Data) throws -> Data? {
        while !data.isEmpty {
            let kind = try data.take(4)
            let length = try data.take(4).reversed().reduce(0) { $0 * 256 + Int($1) }
            let bytes = try data.take(length)
            if kind == Data("XMP ".utf8) { return bytes }
            if length % 2 == 1 { _ = try data.take(1) }
        }
        return nil
    }

    private static func gif(_ data: inout Data) throws -> Data? {
        func skipColorTable(_ flags: Int, in data: inout Data) throws {
            if flags & 0x80 != 0 { _ = try data.take(6 << (flags & 7)) }
        }
        _ = try data.take(10)
        let flags = try data.integer(1)
        _ = try data.take(2)
        try skipColorTable(flags, in: &data)
        while !data.isEmpty {
            switch try data.integer(1) {
            case 0x21:
                let label = try data.integer(1)
                let header = Data("\u{B}XMP DataXMP".utf8)
                if label == 0xFF, data.starts(with: header) {
                    let packet = data.dropFirst(header.count)
                    let trailer = Data([1] + (0...255).reversed().map(UInt8.init) + [0])
                    guard let end = packet.range(of: trailer) else { return nil }
                    return packet[..<end.lowerBound]
                }
            case 0x2C:
                _ = try data.take(8)
                let flags = try data.integer(1)
                try skipColorTable(flags, in: &data)
                _ = try data.take(1)
            default: return nil
            }
            while true {
                let count = try data.integer(1)
                if count == 0 { break }
                _ = try data.take(count)
            }
        }
        return nil
    }

    // MARK: - ISO base media files

    private static func movieOrHEIC(_ file: Data) throws -> Data? {
        let xmpID: [UInt8] = [
            0xBE, 0x7A, 0xCF, 0xCB, 0x97, 0xA9, 0x42, 0xE8, 0x9C, 0x71, 0x99, 0x94, 0x91, 0xE3, 0xAF, 0xAC,
        ]
        func packet(_ bytes: Data, depth: Int) throws -> Data? {
            var boxes = bytes
            while boxes.count >= 8 {
                let (kind, body) = try boxes.box()
                switch kind {
                case "uuid" where body.starts(with: xmpID): return body.dropFirst(xmpID.count)
                case "XMP_": return body
                case "moov", "udta":
                    if depth < 2, let found = try packet(body, depth: depth + 1) { return found }
                case "meta" where depth == 0:
                    if let found = try heic(body.dropFirst(4), file: file) { return found }
                default: continue
                }
            }
            return nil
        }
        return try packet(file, depth: 0)
    }

    /// A HEIC file describes the XMP as a MIME item. Its extents can be separate from the image data,
    /// anywhere in the file or relative to the item data box.
    private static func heic(_ metadata: Data, file: Data) throws -> Data? {
        var boxes = metadata
        var xmpItem: Int?
        var locations = Data()
        var itemData = Data()
        while boxes.count >= 8 {
            var (kind, body) = try boxes.box()
            switch kind {
            case "iinf":
                let version = try body.integer(1)
                _ = try body.take(3)
                let count = try body.integer(version == 0 ? 2 : 4)
                for _ in 0..<count {
                    var (type, entry) = try body.box()
                    guard type == "infe" else { continue }
                    let version = try entry.integer(1)
                    _ = try entry.take(3)
                    let id = try entry.integer(version == 3 ? 4 : 2)
                    _ = try entry.take(2)
                    if version >= 2, try entry.take(4) != Data("mime".utf8) { continue }
                    _ = try entry.cString()
                    if try entry.cString() == "application/rdf+xml" { xmpItem = id }
                }
            case "iloc": locations = body
            case "idat": itemData = body
            default: continue
            }
        }
        guard let xmpItem else { return nil }
        let version = try locations.integer(1)
        _ = try locations.take(3)
        let sizes = try locations.integer(1)
        let baseAndIndex = try locations.integer(1)
        let count = try locations.integer(version < 2 ? 2 : 4)
        for _ in 0..<count {
            let id = try locations.integer(version < 2 ? 2 : 4)
            let method = version == 0 ? 0 : try locations.integer(2) & 15
            let reference = try locations.integer(2)
            let base = try locations.integer(baseAndIndex >> 4)
            let extents = try locations.integer(2)
            var result = Data()
            for _ in 0..<extents {
                if version != 0 { _ = try locations.take(baseAndIndex & 15) }
                let offset = try locations.integer(sizes >> 4)
                let length = try locations.integer(sizes & 15)
                guard id == xmpItem else { continue }
                let source = method == 0 ? file : itemData
                guard method <= 1, reference == 0, base <= source.count, offset <= source.count - base,
                    length <= source.count - base - offset, result.count <= file.count - length
                else { throw UnexpectedContent() }
                result.append(source.dropFirst(base + offset).prefix(length))
            }
            if id == xmpItem { return result }
        }
        return nil
    }
}

/// A bounded cursor over a slice. Skipping a box does not copy its contents.
extension Data {
    fileprivate mutating func take(_ length: Int) throws -> Data {
        guard length >= 0, length <= count else { throw UnexpectedContent() }
        let bytes = prefix(length)
        self = dropFirst(length)
        return bytes
    }

    fileprivate mutating func integer(_ width: Int) throws -> Int {
        guard width <= 8 else { throw UnexpectedContent() }
        let value = try take(width).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard let value = Int(exactly: value) else { throw UnexpectedContent() }
        return value
    }

    fileprivate mutating func cString() throws -> String {
        guard let end = firstIndex(of: 0) else { throw UnexpectedContent() }
        let text = String(decoding: self[..<end], as: UTF8.self)
        self = self[(end + 1)...]
        return text
    }

    fileprivate mutating func box() throws -> (String, Data) {
        let size = try integer(4)
        let kind = String(decoding: try take(4), as: UTF8.self)
        let length: Int
        switch size {
        case 0: length = count
        case 1: length = try integer(8) - 16
        default: length = size - 8
        }
        return (kind, try take(length))
    }
}
