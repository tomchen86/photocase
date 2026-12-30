import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// The photo that is held while the size of the thumbnails changes, and how one size fades into the next. At 1,000 points
/// the five sizes have 11, 8, 6, 4, and 3 columns, each 88.91, 122.25, 164, 246, and 328 points wide with the space
/// beside it.
@Suite @MainActor struct GridZoomTests {
    /// Where the held photo is in what is drawn of a size.
    private func place(_ app: TestApp, size: Int) throws -> GridLayer.HeldPlace {
        let layer = try #require(app.model.layers.first { $0.layout.size == size }, "size \(size) is not drawn")
        return try #require(layer.held, "no photo is held at size \(size)")
    }

    // MARK: - The held photo

    /// The fifteenth photo stands in the third of six columns.
    @Test(arguments: [
        (fingers: 0.6, size: 0, column: 4, empty: 1), (0.6, 1, 3, 5), (1.0, 2, 2, 0), (1.7, 3, 1, 3), (1.7, 4, 1, 2),
    ])
    func BROWSE_55_1_putsThePhotoIntoTheColumnAtItsPlace(fingers: Double, size: Int, column: Int, empty: Int)
        async throws
    {
        let app = try TestApp(.mac)
        let photos = try await app.addNumbered(40)
        app.model.pinch(to: 1, around: photos[14])

        app.model.pinch(to: fingers, around: photos[14])

        #expect(app.model.heldPhoto == photos[14])
        let place = try place(app, size: size)
        #expect(place.column == column)
        #expect(place.emptyPlaces == empty)

        // By the place that it had, not by one on the way.
        app.model.pinch(to: 1, around: photos[14])
        #expect(app.model.layers.map(\.held) == [.init(column: 2, emptyPlaces: 0, middle: 418)])
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_55_1_leadsThePhotoInAStraightLine(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let photos = try await app.addNumbered(40)
        app.model.pinch(to: 1, around: photos[14])

        // From the middle of the third of six columns to that of the second of four, which are 82 points wider.
        for (fingers, middle) in [(1.0, 418.0), (1.125, 407.75), (1.25, 397.5), (1.375, 387.25), (1.5, 377)] {
            app.model.pinch(to: fingers, around: photos[14])
            app.watch(for: 0.1)
            for layer in app.model.layers {
                #expect(abs(try #require(layer.held).middle - middle) < 0.01, "at \(fingers): \(layer)")
            }
        }
    }

    @Test func BROWSE_55_1_leavesTheColumnsSo() async throws {
        let app = try TestApp()
        let photos = try await app.addNumbered(40)
        app.model.pinch(to: 1, around: photos[14])
        app.model.pinch(to: 1.7, around: photos[14])
        app.model.endPinch()
        app.watch(for: 1)
        #expect(
            app.model.layers == [
                GridLayer(layout: app.model.layout, strength: 1, held: .init(column: 1, emptyPlaces: 3, middle: 377))
            ])

        // The same width once more is no other width.
        app.model.fit(width: 1000, isCompact: false)
        #expect(app.model.heldPhoto == photos[14])

        // From there to the next size: back to the third of six.
        app.model.see([photos[14]])
        app.model.perform(.smaller)
        app.watch(for: 1)
        #expect(app.model.layers.map(\.held) == [.init(column: 2, emptyPlaces: 0, middle: 418)])
    }

    @Test func BROWSE_55_1_countsInTheSectionOfEachSize() async throws {
        let app = try TestApp(.mac)
        let folder = try TestFolder(named: "旅遊")
        for number in 1...3 { try folder.photo("b\(number).png", taken: "2026:02:0\(9 - number) 10:00:00") }
        for number in 1...5 { try folder.photo("a\(number).png", taken: "2026:01:0\(9 - number) 10:00:00") }
        try folder.makeLibrary()
        try await app.add(folder)
        try #require(app.model.grid.sections.map(\.items.count) == [3, 5])

        // The third of January is the sixth of the year.
        app.model.pinch(to: 1, around: "a3.png")
        #expect(app.model.layers.map(\.held) == [.init(column: 2, emptyPlaces: 0, middle: 418)])
        app.model.pinch(to: 0.9, around: "a3.png")
        #expect(app.model.layers.map(\.held?.column) == [3, 2])
        #expect(app.model.layers.map(\.held?.emptyPlaces) == [6, 0])
        app.model.pinch(to: 0.76, around: "a3.png")
        #expect(try place(app, size: 1).column == 3)
        #expect(try place(app, size: 1).emptyPlaces == 6)
    }

    enum Change: CaseIterable {
        case place, order, width
    }

    @Test(arguments: Change.allCases)
    func BROWSE_55_1_beginsInTheFirstColumnAgain(after change: Change) async throws {
        let app = try TestApp()
        let photos = try await app.addNumbered(40)
        app.model.pinch(to: 1, around: photos[14])
        app.model.pinch(to: 1.7, around: photos[14])
        app.model.endPinch()
        app.watch(for: 1)
        try #require(app.model.heldPhoto == photos[14])

        switch change {
        case .place: app.model.enter(.unfiled)
        case .order: app.model.sort(ascending: false)
        case .width: app.model.fit(width: 900, isCompact: false)
        }
        await app.model.finishWork()

        #expect(app.model.heldPhoto == nil)
        #expect(app.model.layers == [GridLayer(layout: app.model.layout, strength: 1, held: nil)])
    }

    @Test func BROWSE_55_1_keepsTheColumnWhenPhotosCome() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        for number in 10..<50 { try folder.image("\(number).png") }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.sort(by: .filename)
        app.model.pinch(to: 1, around: "24.png")
        app.model.pinch(to: 1.7, around: "24.png")
        app.model.endPinch()
        app.watch(for: 1)
        #expect(app.model.layers.first?.held?.emptyPlaces == 3)

        try folder.image("01.png")
        await app.perform(.refresh)
        #expect(app.model.layers.map(\.held) == [.init(column: 1, emptyPlaces: 2, middle: 377)])
    }

    @Test func BROWSE_55_1_putsTheColumnsStraightOutOfSight() async throws {
        let app = try TestApp()
        try await app.addTwoMonthsZoomed()
        let places = app.model.layers
        try #require(places.map(\.held?.emptyPlaces) == [2])

        // Its last row is still seen, whose photos would move.
        app.model.see(["a8.png", "a5.png", "b19.png"])
        #expect(app.model.layers == places)
        #expect(app.model.heldPhoto == "b15.png")

        app.model.see(["a5.png", "a2.png"])
        #expect(app.model.heldPhoto == nil)
        #expect(app.model.layers == [GridLayer(layout: app.model.layout, strength: 1, held: nil)])
        for _ in 1...8 { app.model.moveSelection(.right) }
        try #require(app.model.selected == "a8.png")
        app.model.moveSelection(.down)
        #expect(app.model.selected == "b13.png")
    }

    @Test func BROWSE_55_1_holdsThePhotoWhateverIsSeenMeanwhile() async throws {
        let app = try TestApp()
        try await app.addTwoMonthsZoomed()
        app.model.pinch(to: 1, around: "b15.png")
        app.model.pinch(to: 0.8, around: "b15.png")
        let places = app.model.layers

        app.model.see(["a5.png", "a2.png"])

        #expect(app.model.heldPhoto == "b15.png")
        #expect(app.model.layers == places)
    }

    /// Two fingers on another month, while the one of before is still on the screen: nothing there may jump.
    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_55_1_leavesTheSectionOfBefore(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        try await app.addTwoMonthsZoomed()
        let before = app.model.layers
        let earlier = GridLayer.EarlierPlaces(photo: "b15.png", emptyPlaces: 2)

        app.model.pinch(to: 1, around: "a2.png")
        #expect(app.model.heldPhoto == "a2.png")
        #expect(app.model.layers.map(\.held) == [.init(column: 1, emptyPlaces: 0, middle: 377)])
        #expect(app.model.layers.map(\.earlier) == [earlier])
        app.model.pinch(to: 0.9, around: "a2.png")
        #expect(app.model.layers.map(\.layout.columns) == [6, 4])
        #expect(app.model.layers.map(\.earlier) == [nil, earlier])

        // Back at the size where it began, the grid is as it was.
        app.model.pinch(to: 1, around: "a2.png")
        app.model.endPinch()
        app.watch(for: 2)
        #expect(app.model.layers == before)
        #expect(app.model.heldPhoto == "b15.png")

        app.model.pinch(to: 1, around: "a2.png")
        app.model.pinch(to: 0.66, around: "a2.png")
        app.model.endPinch()
        app.watch(for: 2)
        #expect(app.model.heldPhoto == "a2.png")
        #expect(app.model.layers.map(\.held) == [.init(column: 2, emptyPlaces: 1, middle: 418)])
        #expect(app.model.layers.map(\.earlier) == [nil])
    }

    @Test func BROWSE_55_1_holdsTheNextPhotoWhereOneLeaves() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        for number in 10..<50 { try folder.image("\(number).png") }
        try folder.makeLibrary()
        try await app.add(folder)
        app.model.sort(by: .filename)
        app.model.pinch(to: 1, around: "24.png")
        app.model.pinch(to: 1.7, around: "24.png")
        app.model.endPinch()
        app.watch(for: 1)
        try #require(app.model.layers.map(\.held) == [.init(column: 1, emptyPlaces: 3, middle: 377)])

        try folder.remove("24.png")
        await app.perform(.refresh)
        #expect(app.model.heldPhoto == "25.png")
        #expect(app.model.layers.map(\.held) == [.init(column: 1, emptyPlaces: 3, middle: 377)])

        for number in 25..<50 { try folder.remove("\(number).png") }
        await app.perform(.refresh)
        #expect(app.model.heldPhoto == "23.png")
        #expect(app.model.layers.map(\.held) == [.init(column: 0, emptyPlaces: 3, middle: 131)])
    }

    @Test func BROWSE_55_1_holdsTheNextPhotoWhereOneIsHiddenUnderTheFingers() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        for number in 10..<50 { try folder.image("\(number).png") }
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        app.model.sort(by: .filename)
        await app.perform(.hideRestricted)
        app.model.pinch(to: 1, around: "24.png")
        app.model.pinch(to: 0.9, around: "24.png")
        let places = app.model.layers.map(\.held)
        try #require(places.map(\.?.column) == [3, 2])

        try folder.library().set("24.png", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        await app.refresh()

        try #require(!app.photos.contains("24.png"))
        #expect(app.model.heldPhoto == "25.png")
        #expect(app.model.layers.map(\.held) == places)
    }

    @Test func BROWSE_55_1_movesTheSelectionByTheColumnsAsTheyAre() async throws {
        let app = try TestApp()
        try await app.addTwoMonthsZoomed()
        // From the last of six columns to the last of four.
        try #require(app.model.layers.first?.held == .init(column: 3, emptyPlaces: 2, middle: 869))

        app.model.moveSelection(.right)
        let steps: [(from: String, key: AppModel.Direction, to: String)] = [
            ("a5", .down, "b10"), ("a8", .down, "b11"), ("b10", .up, "a7"), ("b11", .up, "a8"), ("a4", .down, "a8"),
            ("b10", .down, "b14"), ("b11", .down, "b15"),
            ("b12", .up, "b10"), ("b13", .up, "b10"), ("b14", .up, "b10"), ("b15", .up, "b11"), ("b11", .right, "b12"),
            ("b16", .down, "b16"), ("b19", .up, "b15"),
        ]
        let order = app.model.grid.sections.flatMap(\.items).map(\.photo)
        for step in steps {
            let (from, to) = (PhotoPath(step.from + ".png"), PhotoPath(step.to + ".png"))
            while let selected = app.model.selected, selected != from {
                let isBefore = try #require(order.firstIndex(of: selected)) < #require(order.firstIndex(of: from))
                app.model.moveSelection(isBefore ? .right : .left)
            }
            app.model.moveSelection(step.key)
            #expect(app.model.selected == to, "\(step.from) \(step.key)")
        }
    }

    @Test func BROWSE_55_1_holdsThePhotoInTheMiddleForAKey() async throws {
        let app = try TestApp(.mac)
        let photos = try await app.addNumbered(40)
        app.model.see([photos[14], photos[13], photos[20]])

        app.model.perform(.larger)
        #expect(app.model.heldPhoto == photos[14])
        #expect(
            app.model.layers == [
                GridLayer(
                    layout: GridLayout(size: 2, columns: 6, width: 156, spacing: 8, edge: 12, scale: 1), strength: 1,
                    held: .init(column: 2, emptyPlaces: 0, middle: 418))
            ])

        // The same one while the grid still moves, whatever is in the middle by then.
        app.watch(for: 0.1)
        app.model.see([photos[8]])
        app.model.perform(.larger)
        #expect(app.model.heldPhoto == photos[14])
        app.watch(for: 1)
        #expect(app.model.layers.map(\.held) == [.init(column: 1, emptyPlaces: 2, middle: 500)])
    }

    @Test func BROWSE_55_1_holdsThePhotoThatIsTapped() async throws {
        let app = try TestApp(.iPhone)
        let photos = try await app.addNumbered(40)
        app.model.fit(width: 402, isCompact: true)
        app.setSize(0)
        app.watch(for: 1)
        app.model.see([photos[20]])

        app.model.press(photos[9])
        app.watch(for: 1)

        #expect(app.model.heldPhoto == photos[9])
        #expect(app.model.layers.first?.held?.column == 2)
        #expect(app.model.layers.first?.held?.emptyPlaces == 3)
    }

    // MARK: - How strong each size is drawn

    /// How far the grid is on the way from four columns to six, and how strong the six and the four are.
    @Test(arguments: [
        (1.45, 0.1, 0.037, 0.99), (1.375, 0.25, 0.2, 0.938), (1.25, 0.5, 0.611, 0.75), (1.125, 0.75, 0.948, 0.438),
        (1.05, 0.9, 1, 0.19),
    ])
    func BROWSE_56_1_fadesByTheWidthOnAMac(fingers: Double, way: Double, beneath: Double, above: Double) throws {
        let app = try TestApp(.mac)
        for start in [2, 3] {
            app.setSize(start)
            app.watch(for: 1)
            app.model.pinch(to: 1, around: nil)
            #expect(app.drawn == [.init(size: start, strength: 1)])

            app.model.pinch(to: start == 2 ? fingers : fingers / 1.5, around: nil)

            let expected = [TestApp.Drawn(size: 2, strength: beneath), .init(size: 3, strength: above)]
            #expect(app.drawn == expected, "from size \(start), \(way) of the way")
            // Fingers that rest change nothing.
            app.watch(for: 2)
            #expect(app.drawn == expected, "from size \(start), \(way) of the way, two seconds later")
            app.model.endPinch()
            app.watch(for: 1)
        }
    }

    @Test(arguments: [Surroundings.Device.iPhone, .iPad])
    func BROWSE_56_1_fadesByTheClockOnAnIPhoneAndAnIPad(device: Surroundings.Device) throws {
        let app = try TestApp(device)
        // The width and the size of the scenarios, which an iPhone does not begin with.
        app.setNarrow(false)
        app.setSize(2)
        app.watch(for: 1)
        app.model.pinch(to: 1, around: nil)

        // Apart: the size with fewer columns comes in over the other, which stays, for the sides.
        app.model.pinch(to: 1.2, around: nil)
        #expect(app.drawn == [.init(size: 2, strength: 1)])
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 0.5)])
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 1)])
        app.watch(for: 1)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 1)])
        app.model.pinch(to: 1.5, around: nil)
        app.watch(for: 1.0 / 60)
        #expect(app.drawn == [.init(size: 3, strength: 1)])
    }

    @Test func BROWSE_56_1_fillsTheSidesAtOnce() throws {
        let app = try TestApp()
        app.model.pinch(to: 1, around: nil)

        // Together: the size with more columns is there from the first moment, beneath the other, which goes.
        app.model.pinch(to: 0.99, around: nil)
        #expect(app.drawn == [.init(size: 1, strength: 1), .init(size: 2, strength: 1)])
        app.watch(for: 1)
        #expect(app.drawn == [.init(size: 1, strength: 1), .init(size: 2, strength: 1)])
        app.model.pinch(to: 0.9, around: nil)
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 1, strength: 1), .init(size: 2, strength: 0.5)])
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 1, strength: 1)])
    }

    @Test func BROWSE_56_1_beginsAfterATenthOfTheWay() throws {
        let app = try TestApp()
        app.model.pinch(to: 1, around: nil)
        app.model.pinch(to: 1.04, around: nil)
        app.watch(for: 1)
        #expect(app.drawn == [.init(size: 2, strength: 1)])
        app.model.pinch(to: 1.06, around: nil)
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 0.5)])

        // A little back changes nothing, a tenth of the way turns it round, from where it is.
        app.model.pinch(to: 1.25, around: nil)
        app.model.pinch(to: 1.21, around: nil)
        app.watch(for: 0.1)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 0.643)])
        app.model.pinch(to: 1.19, around: nil)
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 0.143)])
        app.watch(for: 0.35)
        #expect(app.drawn == [.init(size: 2, strength: 1)])
    }

    @Test func BROWSE_56_1_neverJumpsOnAFastPinch() throws {
        let app = try TestApp()
        app.setSize(0)
        app.watch(for: 1)
        app.model.pinch(to: 1, around: nil)
        var before = app.drawn
        // Through all five sizes and back in half a second each way.
        let steps = Array(1...30) + (0..<30).reversed()
        for step in steps {
            let fingers = 1 + Double(step) * 0.1
            app.model.pinch(to: fingers, around: nil)
            app.watch(for: 1.0 / 60)
            let now = app.drawn
            #expect(now.first?.strength == 1)
            // What was seen through nothing is still as strong, but for the 0.024 of one picture.
            for old in before {
                let new = now.first { $0.size == old.size }?.strength ?? 0
                let isCovered = now.contains { $0.size > old.size && $0.strength == 1 }
                #expect(isCovered || abs(new - old.strength) < 0.025, "\(before) to \(now) at \(fingers)")
            }
            before = now
        }
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_56_1_aKeyLooksLikeAPinch(device: Surroundings.Device) throws {
        let app = try TestApp(device)

        app.model.perform(.larger)

        #expect(app.model.layout.columns == 4)
        #expect(app.drawn == [.init(size: 2, strength: 1)])
        app.watch(for: 0.15)
        let expected = device == .mac ? [0.385, 0.865] : [1, 0.214]
        #expect(app.drawn == [.init(size: 2, strength: expected[0]), .init(size: 3, strength: expected[1])])
        #expect(app.model.isZooming)
        app.watch(for: 1)
        #expect(app.drawn == [.init(size: 3, strength: 1)])
        #expect(!app.model.isZooming)
    }

    /// A screen can show 120 pictures in a second, or miss some.
    @Test(arguments: [Surroundings.Device.mac, .iPad], [20.0, 40, 120])
    func BROWSE_56_1_goesByTheClockNotByThePictures(device: Surroundings.Device, pictures: Double) throws {
        let app = try TestApp(device)
        app.model.perform(.larger)

        app.watch(for: 0.05, pictures: pictures)
        #expect(abs(app.model.strengthOfTexts - 0.667) < 0.001)
        app.watch(for: 0.1, pictures: pictures)

        let expected = device == .mac ? [0.385, 0.865] : [1, 0.214]
        #expect(app.drawn == [.init(size: 2, strength: expected[0]), .init(size: 3, strength: expected[1])])
        #expect(abs(try #require(app.model.layers.last).layout.scale - 0.87737) < 0.0001)
        #expect(app.model.strengthOfTexts == 0)
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_56_1_hidesTheTextsMeanwhile(device: Surroundings.Device) throws {
        let app = try TestApp(device)
        #expect(app.model.strengthOfTexts == 1)
        app.model.pinch(to: 1, around: nil)
        app.watch(for: 1)
        #expect(app.model.strengthOfTexts == 1)

        app.model.pinch(to: 1.02, around: nil)
        app.watch(for: 0.1)
        #expect(abs(app.model.strengthOfTexts - 0.333) < 0.001)
        app.watch(for: 1)
        #expect(app.model.strengthOfTexts == 0)

        app.model.endPinch()
        while app.model.layers.count > 1 || app.model.layers[0].layout.scale != 1 {
            #expect(app.model.strengthOfTexts == 0)
            app.watch(for: 1.0 / 60)
            try #require(app.model.isZooming)
        }
        let before = app.model.strengthOfTexts
        #expect(before < 0.1)
        app.watch(for: 0.1)
        #expect(abs(app.model.strengthOfTexts - before - 0.5) < 0.001)
        app.watch(for: 0.2)
        #expect(app.model.strengthOfTexts == 1)
        #expect(!app.model.isZooming)
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func BROWSE_56_1_onlyFadesWithLessMotion(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let photos = try await app.addNumbered(40)
        app.model.reducesMotion = true
        app.model.pinch(to: 1, around: photos[14])
        app.model.pinch(to: 1.2, around: photos[14])
        app.watch(for: 1)
        #expect(app.drawn == [.init(size: 2, strength: 1)])
        #expect(app.model.layers.allSatisfy { $0.layout.scale == 1 })

        app.model.pinch(to: 1.3, around: photos[14])
        app.watch(for: 0.1)
        #expect(app.drawn == [.init(size: 2, strength: 1), .init(size: 3, strength: 0.4)])
        #expect(app.model.layers.allSatisfy { $0.layout.scale == 1 })
        #expect(app.model.layers.map(\.held?.middle) == [418, 377])
        app.watch(for: 0.15)
        #expect(app.drawn == [.init(size: 3, strength: 1)])
        app.model.endPinch()

        app.model.perform(.smaller)
        app.watch(for: 0.1)
        #expect(app.drawn == [.init(size: 3, strength: 1), .init(size: 2, strength: 0.4)])
        #expect(app.model.layers.allSatisfy { $0.layout.scale == 1 })
    }
}
