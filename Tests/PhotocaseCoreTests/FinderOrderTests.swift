import Foundation
import PhotocaseCore
import Testing

@Suite struct FinderOrderTests {
    /// The system says how the Finder orders names, and only in the language of this device.
    @Test func sortsNamesAsTheSystemDoes() {
        let pieces = [
            "IMG_", "img ", "2", "10", "01", "１", "照片", "海", "銀", "银", "a", "A", "\u{E1}", "a\u{301}", "が", "か\u{3099}",
            "ｶﾞ", "가", "❤️", "-", "(1)", ".jpg",
        ]
        let names = pieces.flatMap { one in pieces.flatMap { two in [one, one + two, "a" + two + one] } }
        let items = Set(names).map { name in
            PhotoItem(
                photo: PhotoPath(folder: "", filename: name), files: [name], kind: .photo, format: "jpg", size: 1,
                contents: .read)
        }

        let sorted = items.sorted(in: PhotoOrder(.filename, ascending: true), locale: .current).map(\.photo.filename)

        for (one, next) in zip(sorted, sorted.dropFirst()) {
            #expect(one.localizedStandardCompare(next) == .orderedAscending, "\(one) before \(next)")
        }
    }
}
