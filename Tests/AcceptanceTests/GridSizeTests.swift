import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// How large the thumbnails are, and pinching. No library is needed for it.
@Suite @MainActor struct GridSizeTests {
    /// The columns at each of the five sizes, the smallest first.
    static func columns(_ app: TestApp) -> [Int] {
        (0..<5).map { size in
            app.setSize(size)
            return app.model.layout.columns
        }
    }

    // MARK: - Five sizes

    @Test(arguments: [
        (402.0, true, [6, 5, 4, 3, 2]), (1000, false, [11, 8, 6, 4, 3]), (300, false, [3, 2, 1, 1, 1]),
        (90, false, [1, 1, 1, 1, 1]),
    ])
    func BROWSE_12_1_hasAsManyColumnsAsFit(width: Double, isCompact: Bool, columns: [Int]) throws {
        let app = try TestApp()

        app.model.fit(width: width, isCompact: isCompact)

        #expect(Self.columns(app) == columns)
    }

    @Test(arguments: [
        (402.0, true, [65.33, 78.8, 99, 132.67, 200]), (1000, false, [86.91, 120.25, 156, 238, 320]),
    ])
    func BROWSE_12_1_fillsTheRow(width: Double, isCompact: Bool, widths: [Double]) throws {
        let app = try TestApp()

        app.model.fit(width: width, isCompact: isCompact)

        for (size, expected) in widths.enumerated() {
            app.setSize(size)
            #expect(abs(app.model.layout.width - expected) < 0.01, "size \(size): \(app.model.layout.width)")
            #expect(app.model.layout.spacing == (isCompact || size < 2 ? 2 : 8), "size \(size)")
            #expect(app.model.layout.edge == (isCompact ? 0 : 12), "size \(size)")
            #expect(app.model.layout.scale == 1)
        }
    }

    @Test func BROWSE_12_1_changesTheSizeOneAtATime() async throws {
        let app = try TestApp()
        app.model.start()
        await app.model.finishWork()
        #expect(app.model.layout.size == 2)

        var sizes: [Int] = []
        for command in [Command.larger, .larger, .larger, .smaller, .smaller, .smaller, .smaller, .smaller] {
            app.model.perform(command)
            sizes.append(app.model.layout.size)
            #expect(app.model.state(of: .larger).isEnabled == (app.model.layout.size < 4))
            #expect(app.model.state(of: .smaller).isEnabled == (app.model.layout.size > 0))
        }
        #expect(sizes == [3, 4, 4, 3, 2, 1, 0, 0])
    }

    // MARK: - Pinching

    @Test func BROWSE_13_1_followsTheFingers() throws {
        let app = try TestApp()
        let expected: [(fingers: Double, size: Int, columns: Int, scale: Double)] = [
            (1.0, 2, 6, 1), (1.2, 2, 6, 1.2), (1.3, 3, 4, 0.8521), (1.4, 3, 4, 0.9176), (1.1, 2, 6, 1.1),
            (1.8, 4, 3, 0.8775), (10, 4, 3, 1.25), (0.9, 2, 6, 0.9), (0.8, 1, 8, 1.0378), (0.1, 0, 11, 0.85),
        ]

        for step in expected {
            app.model.pinch(to: step.fingers, around: nil)
            let layout = app.model.layout
            #expect(layout.size == step.size, "at \(step.fingers)")
            #expect(layout.columns == step.columns, "at \(step.fingers)")
            #expect(abs(layout.scale - step.scale) < 0.001, "at \(step.fingers): \(layout.scale)")
        }
    }

    @Test(arguments: [(1.4, 3, 4), (1.2, 2, 6), (0.8, 1, 8)])
    func BROWSE_13_1_settlesWhenTheFingersAreLifted(fingers: Double, size: Int, columns: Int) async throws {
        let app = try TestApp()
        app.model.pinch(to: 1, around: nil)
        app.model.pinch(to: fingers, around: nil)

        app.model.endPinch()

        #expect(app.model.layout.size == size)
        #expect(app.model.layout.columns == columns)
        #expect(app.model.layout.scale == 1)
        await app.restart()
        #expect(app.model.layout.size == size)
        // The next pinch starts from there.
        app.model.pinch(to: 1, around: nil)
        #expect(app.model.layout.columns == columns)
        #expect(app.model.layout.scale == 1)
    }

    @Test func BROWSE_13_1_keepsTheSizeWhereSeveralAreAsWide() throws {
        let app = try TestApp()
        app.model.fit(width: 300, isCompact: false)
        for size in 2..<5 {
            app.setSize(size)
            app.model.pinch(to: 1, around: nil)
            app.model.endPinch()
            #expect(app.model.layout.size == size)
        }
    }

    @Test func BROWSE_13_1_keepsThePhotoUnderTheFingersInView() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.image("a.png")
        try folder.image("b.png")
        try folder.makeLibrary()
        try await app.add(folder)

        app.model.pinch(to: 1.4, around: "b.png")

        #expect(app.model.inView?.photo == "b.png")
        // The view does not scroll again at each movement.
        let inView = app.model.inView
        app.model.pinch(to: 1.5, around: "b.png")
        #expect(app.model.inView == inView)
    }

    // MARK: - A tap on an iPhone

    @Test func BROWSE_15_1_zoomsInAtATapOnAnIPhone() async throws {
        let app = try TestApp(.iPhone)
        app.model.fit(width: 402, isCompact: true)
        let folder = try TestFolder(named: "旅遊")
        try folder.image("旅行/a.png")
        try folder.image("旅行/b.png")
        try folder.makeLibrary()
        try await app.add(folder)
        app.setSize(0)

        for size in [1, 2, 2] {
            app.model.press("旅行/b.png")
            #expect(app.model.layout.size == size)
            #expect(app.model.inView?.photo == "旅行/b.png")
            #expect(app.model.selected == nil)
            #expect(app.model.places == [.allPhotos])
        }
    }

    @Test(arguments: [Surroundings.Device.iPad, .mac])
    func BROWSE_15_1_keepsTheSizeOnOtherDevices(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let folder = try TestFolder(named: "旅遊")
        try folder.image("b.png")
        try folder.makeLibrary()
        try await app.add(folder)
        app.setSize(0)

        app.model.press("b.png")

        #expect(app.model.layout.size == 0)
    }
}
