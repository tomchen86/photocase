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

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_13_2_followsTheFingers(device: Surroundings.Device) throws {
        let app = try TestApp(device)
        let expected: [(fingers: Double, size: Int, columns: Int, scale: Double)] = [
            (1.0, 2, 6, 1), (1.2, 2, 6, 1.2), (1.24, 3, 4, 0.8267), (1.4, 3, 4, 0.9333), (1.1, 2, 6, 1.1),
            (1.8, 4, 3, 0.9), (10, 4, 3, 1.25), (2.4, 4, 3, 1.03), (0.9, 2, 6, 0.9), (0.8, 1, 8, 1.0732),
            (0.5, 0, 11, 0.9883), (0.1, 0, 11, 0.95),
        ]

        for step in expected {
            app.model.pinch(to: step.fingers, around: nil)
            let layout = app.model.layout
            #expect(layout.size == step.size, "at \(step.fingers)")
            #expect(layout.columns == step.columns, "at \(step.fingers)")
            #expect(abs(layout.scale - step.scale) < 0.0002, "at \(step.fingers): \(layout.scale)")
        }
    }

    /// Of each size that is drawn, those beneath first, the columns and how wide one is with the space beside it.
    @Test(arguments: [
        (1.0, [6], 164.0), (1.2, [6, 4], 196.8), (1.5, [4], 246), (1.8, [4, 3], 295.2), (2.4, [3], 337.84),
        (0.9, [8, 6], 147.6), (0.6, [11, 8], 98.4), (0.5, [13, 11], 87.873), (0.1, [13, 11], 84.464),
    ])
    func BROWSE_13_2_drawsTheTwoSizesOverEachOther(fingers: Double, columns: [Int], width: Double) throws {
        let app = try TestApp(.mac)
        app.model.pinch(to: 1, around: nil)

        app.model.pinch(to: fingers, around: nil)

        #expect(app.model.layers.map(\.layout.columns) == columns)
        for layout in app.model.layers.map(\.layout) {
            #expect(abs((layout.width + layout.spacing) * layout.scale - width) < 0.01, "\(layout)")
        }
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad], [(402.0, true), (1000, false), (1733, false), (300, false)])
    func BROWSE_13_2_leavesNoSideEmpty(device: Surroundings.Device, grid: (width: Double, isCompact: Bool)) async throws
    {
        let app = try TestApp(device)
        let photos = try await app.addNumbered(40)
        app.model.fit(width: grid.width, isCompact: grid.isCompact)
        // Together, and apart again.
        let together = Array(stride(from: 1, to: 0.2, by: -0.07)), apart = Array(stride(from: 0.3, to: 4, by: 0.31))

        for size in 0..<5 {
            for photo in photos[20...] {
                app.model.fit(width: grid.width + 1, isCompact: grid.isCompact)
                app.model.fit(width: grid.width, isCompact: grid.isCompact)
                app.setSize(size)
                app.watch(for: 1)
                for fingers in together + apart {
                    app.model.pinch(to: fingers, around: photo)
                    app.watch(for: 0.05)
                    let layer = try #require(app.model.layers.first)
                    let held = try #require(layer.held)
                    // Each column with half the space on both sides, as the grid is at rest.
                    let (layout, space) = (layer.layout, layer.layout.spacing / 2)
                    let column = (layout.width + layout.spacing) * layout.scale
                    let left = held.middle - (Double(held.column) + 0.5) * column
                    let right = left + Double(layout.columns) * column
                    let isWhole = left < layout.edge - space + 0.01 && right > grid.width - layout.edge + space - 0.01
                    #expect(isWhole, "\(photo) from size \(size) at \(fingers): \(left) to \(right)")
                    if !isWhole { return }
                }
                app.model.endPinch()
                app.watch(for: 1)
            }
        }
    }

    @Test(arguments: [(1.4, 3, 4), (1.2, 2, 6), (0.8, 1, 8)])
    func BROWSE_13_2_settlesWhenTheFingersAreLifted(fingers: Double, size: Int, columns: Int) async throws {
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

    /// The first four are how Photos was let go on a Mac, moving, and the same at rest.
    @Test(
        arguments: [
            (from: 4, fingers: 0.565, speed: -2.0, to: 2), (4, 0.565, 0, 3), (4, 0.626, 1.7, 4), (4, 0.626, 0, 3),
            (4, 0.7, -4, 1), (4, 0.5, -9, 0), (0, 1.5, 40, 4),
        ], [false, true])
    func BROWSE_13_2_goesOnAtTheSpeedOfTheFingers(
        lift: (from: Int, fingers: Double, speed: Double, to: Int), reducesMotion: Bool
    ) throws {
        let app = try TestApp(.mac)
        app.model.fit(width: 1200, isCompact: false)
        try #require(Self.columns(app) == [14, 10, 7, 5, 3])
        app.setSize(lift.from)
        app.watch(for: 1)
        app.model.reducesMotion = reducesMotion
        app.model.pinch(to: 1, around: nil)
        app.model.pinch(to: lift.fingers, around: nil)
        let (drawn, scale) = (app.drawn, try #require(app.model.layers.last?.layout.scale))

        app.model.endPinch(speed: lift.speed)

        #expect(app.model.layout.size == lift.to)
        #expect(app.model.layout.scale == 1)
        // It begins where the fingers left it.
        if !reducesMotion {
            #expect(app.drawn == drawn)
            #expect(abs(try #require(app.model.layers.last?.layout.scale) - scale) < 1e-9)
        }
        app.watch(for: 1)
        #expect(app.drawn == [.init(size: lift.to, strength: 1)])
        #expect(app.model.layers.map(\.layout) == [app.model.layout])
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_13_2_glidesToTheSize(device: Surroundings.Device) throws {
        let app = try TestApp(device)
        app.model.pinch(to: 1, around: nil)
        app.model.pinch(to: 1.375, around: nil)
        app.watch(for: 0.1)
        let before = try #require(app.model.layers.last?.layout)
        #expect(before.columns == 4)
        #expect(abs(before.scale - 0.91667) < 0.0001)

        app.model.endPinch()

        // Not by a jump, and slower and slower.
        #expect(abs(try #require(app.model.layers.last?.layout.scale) - before.scale) < 1e-9)
        var scales: [Double] = []
        for _ in 0..<36 {
            app.watch(for: 1.0 / 60)
            scales.append(try #require(app.model.layers.first { $0.layout.columns == 4 }?.layout.scale))
        }
        #expect(abs(scales[5] - 0.96935) < 0.0001, "a tenth of a second later: \(scales[5])")
        #expect(zip(scales, scales.dropFirst()).allSatisfy { $0 < $1 })
        #expect(scales.last == 1)
        app.watch(for: 0.2)
        #expect(app.model.layers.map(\.layout) == [app.model.layout])
    }

    @Test func BROWSE_13_2_goesOnFromWhereTheGridIsDrawn() throws {
        let app = try TestApp(.mac)
        app.model.perform(.larger)
        app.watch(for: 0.1)
        let scale = try #require(app.model.layers.last?.layout.scale)
        #expect(abs(scale - 0.87737) < 0.0001)

        app.model.pinch(to: 1, around: nil)
        #expect(abs(try #require(app.model.layers.last?.layout.scale) - scale) < 1e-9)
        app.watch(for: 1)
        #expect(abs(try #require(app.model.layers.last?.layout.scale) - scale) < 1e-9)
    }

    @Test func BROWSE_13_2_keepsTheSizeWhereSeveralAreAsWide() throws {
        let app = try TestApp()
        app.model.fit(width: 300, isCompact: false)
        for size in 2..<5 {
            app.setSize(size)
            app.watch(for: 1)
            app.model.pinch(to: 1, around: nil)
            app.model.endPinch()
            #expect(app.model.layout.size == size)
        }
    }

    @Test func BROWSE_13_2_keepsThePhotoUnderTheFingersInView() async throws {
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
