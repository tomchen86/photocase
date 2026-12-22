import CoreMedia
import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct VideoCodingTests {
    func video(_ codec: FourCharCode, _ name: String, _ bytes: [UInt8], width: Int32 = 64) throws -> VideoCoding {
        var description: CMFormatDescription?
        CMVideoFormatDescriptionCreate(
            allocator: nil, codecType: codec, width: width, height: 48,
            extensions: [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: [name: Data(bytes)]]
                as CFDictionary,
            formatDescriptionOut: &description)
        return VideoCoding(try #require(description))
    }

    /// The system is asked once for all videos of one profile, whatever their size and their parameter sets are.
    @Test func isOfOneKindWithTheOtherVideosOfItsProfile() throws {
        let high = try video(0x6176_6331, "avcC", [1, 100, 0, 30, 255, 1])
        #expect(try video(0x6176_6331, "avcC", [1, 100, 0, 30, 255, 2], width: 1920).kind == high.kind)
        #expect(try video(0x6176_6331, "avcC", [1, 77, 0, 30, 255, 1]).kind != high.kind)

        let main = [UInt8](repeating: 1, count: 19)
        let hevc = try video(0x6876_6331, "hvcC", main + [7, 8])
        #expect(try video(0x6876_6331, "hvcC", main + [9], width: 1920).kind == hevc.kind)
        #expect(try video(0x6876_6331, "hvcC", main.dropLast() + [2, 7, 8]).kind != hevc.kind)
    }

    /// There the hardware decides, and by the size too.
    @Test func isOfAKindOfItsOwnBeyondHigh() throws {
        let video = try video(0x6176_6331, "avcC", [1, 110, 0, 30, 255, 1])
        #expect(video.kind == video)
    }
}
