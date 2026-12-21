import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct EmbeddedXMPTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func compressedPNGText() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("test.png")
        var chunk = Data("XML:com.adobe.xmp\0".utf8)
        chunk.append(contentsOf: [1, 0, 0, 0])
        // A zlib stream for <x/>, including header and checksum.
        chunk.append(contentsOf: [120, 156, 179, 169, 208, 183, 3, 0, 2, 248, 1, 34])
        var png = Data([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, UInt8(chunk.count)])
        png.append(contentsOf: "iTXt".utf8)
        png.append(chunk)
        png.append(contentsOf: [143, 170, 0, 3])
        try png.write(to: url)
        #expect(try EmbeddedXMP.packet(in: url) == Data("<x/>".utf8))
    }

    @Test(arguments: ["wide", "free", "mdat"])
    func paddedMovieIgnoresNestedDescriptions(firstBox: String) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let packet = """
            <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
                     xmlns:dc="http://purl.org/dc/elements/1.1/"
                     xmlns:xmpMM="http://ns.adobe.com/xap/1.0/mm/">
              <rdf:Description>
                <xmpMM:Pantry><rdf:Bag><rdf:li>
                  <rdf:Description dc:title="placed"><dc:subject>other</dc:subject></rdf:Description>
                </rdf:li></rdf:Bag></xmpMM:Pantry>
                <dc:title>movie</dc:title>
              </rdf:Description>
            </rdf:RDF>
            """
        var movie = Data([0, 0, 0, 8])
        movie.append(contentsOf: firstBox.utf8)
        let size = packet.utf8.count + 8 + 2
        movie.append(contentsOf: [0, 0, UInt8(size >> 8), UInt8(size & 255)])
        movie.append(contentsOf: "XMP_".utf8)
        movie.append(contentsOf: packet.utf8)
        movie.append(contentsOf: [0, 0])
        try movie.write(to: root.appendingPathComponent("test.mov"))
        var library = try Library.open(root)
        try library.bringUpToDate()
        #expect(try library.record(of: "test.mov")?.values == RecordValues(title: "movie"))
    }
}
