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

    /// Time goes by for the drawing, a sixtieth of a second at a time.
    func watch(for seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) { model.advanceZoom(by: 1.0 / 60) }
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
