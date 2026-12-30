import Foundation
import PhotocaseAppModel
import PhotocaseCore

extension TestApp {
    /// Adds a library with so many photos, `01.png` and on, in one section at every size, and gives them in order.
    func addNumbered(_ count: Int) async throws -> [PhotoPath] {
        let folder = try TestFolder(named: "旅遊")
        let names = (1...count).map { String(format: "%02d.png", $0) }
        for name in names { try folder.image(name) }
        try folder.makeLibrary()
        try await add(folder)
        model.sort(by: .filename)
        await model.finishWork()
        return names.map { PhotoPath($0) }
    }

    /// Time goes by for the drawing, a picture at a time, 60 or so many in a second. As in the app, nobody tells the model
    /// of it while it says that nothing changes with time.
    func watch(for seconds: Double, pictures: Double = 60) {
        for _ in 0..<Int((seconds * pictures).rounded()) where model.isZooming { model.advanceZoom(by: 1 / pictures) }
    }

    /// Adds a library with `a1.png` to `a8.png` in one month above `b10.png` to `b19.png` in the month before, and zooms
    /// it around `b15.png` from six columns to four, so that two places stay empty before `b10.png`.
    func addTwoMonthsZoomed() async throws {
        let folder = try TestFolder(named: "旅遊")
        for number in 1...8 { try folder.photo("a\(number).png", taken: "2026:02:0\(9 - number) 10:00:00") }
        for number in 10..<20 { try folder.photo("b\(number).png", taken: "2026:01:\(29 - number) 10:00:00") }
        try folder.makeLibrary()
        try await add(folder)
        model.pinch(to: 1, around: "b15.png")
        model.pinch(to: 1.5, around: "b15.png")
        model.endPinch()
        watch(for: 1)
    }

    /// What is drawn, those beneath first: the size and how strong it is.
    var drawn: [Drawn] {
        model.layers.map { Drawn(size: $0.layout.size, strength: ($0.strength * 1000).rounded() / 1000) }
    }

    struct Drawn: Equatable, CustomStringConvertible {
        var size: Int
        var strength: Double
        var description: String { "\(size): \(strength)" }
    }
}
