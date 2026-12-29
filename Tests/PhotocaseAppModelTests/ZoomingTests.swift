import PhotocaseAppModel
import Testing

/// What the view asks for where it cannot draw the way to a size: a click, a scroll, or another place in between.
@MainActor struct ZoomingTests {
    @Test func reachesTheSizeAtOnce() async throws {
        try await withLibrary(.mac) { model, _ in
            model.perform(.smaller)
            model.advanceZoom(by: 0.1)
            try #require(model.isZooming)
            try #require(model.layers.count == 2)

            model.finishZoom()

            #expect(!model.isChangingSize)
            #expect(!model.isZooming)
            #expect(model.strengthOfTexts == 1)
            #expect(model.layers == [model.restingLayer(at: 1)])
        }
    }

    @Test func fingersGoOnFromThere() async throws {
        try await withLibrary(.mac) { model, _ in
            model.pinch(to: 1.2, around: "旅行/a.png")
            model.finishZoom()
            #expect(model.layout.scale == 1)

            model.pinch(to: 1.5, around: "旅行/a.png")

            #expect(model.layout.size == 3)
            #expect(abs(model.layout.column * model.layout.scale - 164 * 1.5 / 1.2) < 0.001)
        }
    }
}
