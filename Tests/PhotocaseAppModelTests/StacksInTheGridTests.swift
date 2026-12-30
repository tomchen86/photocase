import Foundation
import ImageIO
import PhotocaseCore
import Testing
import UniformTypeIdentifiers

@testable import PhotocaseAppModel

/// Sets in the grid beyond the spec: what the cell of a stack has, also in a view that is a step behind, and random checks of
/// where the stacks stand and of what is selected.
@Suite @MainActor struct StacksInTheGridTests {
    private let locale = Locale(identifier: "zh_Hant_TW")
    private let secret: TagPath = "分級|限制級"

    /// Numbers that look random and are the same in each run.
    private struct Lot: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
        mutating func number(_ range: ClosedRange<Int>) -> Int { .random(in: range, using: &self) }
    }

    // MARK: - What a stack has

    /// The files of `withLibrary` have no thumbnails.
    private func writeCover(_ file: URL) throws {
        let context = CGContext(
            data: nil, width: 8, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        let to = try #require(CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(to, try #require(context?.makeImage()), nil)
        try #require(CGImageDestinationFinalize(to))
    }

    @Test func hasTheCoverAndANumberAtEverySize() async throws {
        try await withLibrary(more: ["漫畫/2.png", "漫畫/3.png", "漫畫/4.png", "短/1.mov", "短/2.png"]) {
            model, library in
            try writeCover(library.appendingPathComponent("漫畫/1.png"))
            model.perform(.refresh)
            await model.finishWork()
            for folder in ["漫畫", "短"] { model.choose(.makeSet, on: .folder(folder)) }
            await model.finishWork()
            let grid = model.grid
            for square in [true, false] {
                if !square { model.perform(.square) }
                let cover = try #require(model.cell(of: "漫畫/1.png"))
                let video = try #require(model.cell(of: "短/1.mov"))
                try #require(cover.thumbnail != nil && cover.isSquare == square)
                try #require(video.thumbnail == nil && video.badge == .video)
                for size in 0..<5 {
                    let cell = try #require(model.cell(of: "漫畫/1.png", in: grid, size: size))
                    #expect(cell.thumbnail == cover.thumbnail && cell.isSquare == cover.isSquare)
                    #expect(cell.isStack && cell.badge == .pages("4 頁") && cell.name == "套圖 漫畫，4 頁")
                    let short = try #require(model.cell(of: "短/1.mov", in: grid, size: size))
                    #expect(short.thumbnail == nil && short.placeholder == video.placeholder)
                    #expect(short.isSquare == video.isSquare)
                    #expect(short.isStack && short.badge == .pages("2 頁"))
                    let photo = try #require(model.cell(of: "旅行/a.png", in: grid, size: size))
                    #expect(photo == model.cell(of: "旅行/a.png") && !photo.isStack)
                }
            }
        }
    }

    /// A view that is on its way to another grid still asks for the photos of the one before.
    @Test func tellsNothingHiddenInAGridOfBefore() async throws {
        try await withLibrary(more: ["秘密/c.png", "秘密/d.png"]) { model, library in
            try writeCover(library.appendingPathComponent("秘密/a.png"))
            model.perform(.refresh)
            await model.finishWork()
            if model.state(of: .hideRestricted).isOn == true { model.perform(.hideRestricted) }
            model.choose(.makeSet, on: .folder("秘密"))
            await model.finishWork()
            let before = model.grid
            #expect(before.stacks["秘密/a.png"]?.count == "4 頁")
            let cover = try #require(model.cell(of: "秘密/a.png", in: before, size: 4)?.thumbnail)

            model.perform(.hideRestricted)
            let cell = try #require(model.cell(of: "秘密/a.png", in: before, size: 4))
            #expect(cell.badge == .pages("3 頁") && cell.name == "套圖 秘密，3 頁" && cell.thumbnail == cover)

            // The old grid must lose its cover even where two pages still stand as a stack.
            model.perform(.hideRestricted)
            model.perform(.stackSets)
            model.choose(.makePrivate, on: "秘密/a.png")
            await model.finishWork()
            model.perform(.stackSets)
            let whole = model.grid
            #expect(model.cell(of: "秘密/a.png", in: whole, size: 4)?.thumbnail == cover)
            model.perform(.hideRestricted)
            #expect(model.cell(of: "秘密/a.png", in: whole, size: 4) == nil)
            let left = try #require(model.cell(of: "秘密/c.png", in: model.grid, size: 4))
            #expect(left.badge == .pages("2 頁") && left.thumbnail == nil)

            model.perform(.stackSets)
            model.choose(.makePrivate, on: "秘密/c.png")
            await model.finishWork()
            model.perform(.stackSets)
            #expect(model.cell(of: "秘密/a.png", in: whole, size: 4) == nil)
            #expect(model.cell(of: "秘密/d.png", in: whole, size: 4) == model.cell(of: "秘密/d.png"))
            #expect(model.grid.stacks.isEmpty)
        }
    }

    /// The heart is that of all pages which the stack stands for, and of no other.
    @Test func hasAHeartWhereEachOfItsPagesHasOne() async throws {
        try await withLibrary(.iPad, more: ["漫畫/1海.png", "漫畫/2海.png", "漫畫/3海.png", "漫畫/4.png"]) { model, _ in
            model.choose(.makeSet, on: .folder("漫畫"))
            await model.finishWork()
            let cover: PhotoPath = "漫畫/1海.png"
            @MainActor func hasHeart() -> Bool? { model.cell(of: cover, in: model.grid, size: 2)?.isFavorite }
            // Of a stack it would give all pages one.
            model.perform(.stackSets)
            for page in ["漫畫/1海.png", "漫畫/2海.png", "漫畫/3海.png"] as [PhotoPath] {
                model.choose(.favorite, on: page)
            }
            #expect(hasHeart() == true)
            model.perform(.stackSets)
            #expect(model.grid.stacks[cover]?.count == "4 頁" && hasHeart() == false)

            model.search("海")
            await model.finishWork()
            #expect(model.grid.stacks.values.map(\.name) == ["套圖 漫畫，3／4 頁"])
            #expect(hasHeart() == true)
            model.search("")
            await model.finishWork()
            #expect(hasHeart() == false)
            model.choose(.favorite, on: cover)
            #expect(hasHeart() == true)
        }
    }

    // MARK: - An iPhone

    /// What `搜尋` finds is stacked there too, and a set that is opened from it has all of its pages.
    @Test func standsInTheTabsOfAnIPhone() async throws {
        try await withLibrary(more: ["漫畫/1海.png", "漫畫/2海.png", "漫畫/3.png", "海.png"]) { model, _ in
            model.fit(width: 402, isCompact: true)
            let (set, cover) = (Place.folder("漫畫"), "漫畫/1海.png" as PhotoPath)
            @MainActor func things() -> [PhotoPath] { model.grid.sections.flatMap(\.items).map(\.photo) }
            // A card of `選集`.
            model.show(set)
            #expect(model.tab == .collections && model.setMenu.map(\.title) == ["設為套圖"])
            model.choose(.makeSet, on: set)
            await model.finishWork()
            #expect(things().count == 3 && model.grid.stacks.isEmpty && model.setMenu.map(\.title) == ["取消套圖"])

            model.choose(.library)
            #expect(model.places == [.allPhotos] && model.grid.stacks[cover]?.count == "3 頁")
            #expect(model.grid.subtitle(at: cover, isScrolled: false) == "6 張")
            model.view(cover)
            #expect(model.tab == .library && model.places == [.allPhotos, set] && things().count == 3)
            // The order of the grid below is still that of the library.
            #expect(model.sortMenu.order == .byFilename && model.order.key == .taken)
            model.choose(.library)
            #expect(model.places == [.allPhotos] && model.grid.stacks[cover]?.count == "3 頁")

            model.choose(.search)
            #expect(things().isEmpty && model.grid.stacks.isEmpty)
            model.search("海")
            await model.finishWork()
            #expect(Set(things()) == [cover, "海.png"] && model.grid.stacks[cover]?.count == "2／3 頁")
            #expect(model.grid.subtitle(at: cover, isScrolled: false) == "3 張")
            #expect(model.state(of: .stackSets).isEnabled && model.setMenu.isEmpty)
            model.view(cover)
            #expect(model.tab == .search && things() == [cover, "漫畫/2海.png", "漫畫/3.png"])
            model.choose(.search)
            #expect(model.places == [.allPhotos] && model.grid.stacks[cover]?.count == "2／3 頁")
            model.choose(.collections)
            #expect(model.places == [set] && things().count == 3)
        }
    }

    // MARK: - Sets of another device

    @Test func stacksNothingWhileAFingerMovesTheGrid() async throws {
        try await withLibrary(more: ["漫畫/1.png", "漫畫/2.png", "短/1.png", "短/2.png"]) { model, library in
            let own = library.deletingLastPathComponent().appendingPathComponent("other", isDirectory: true)
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            var other = try Library.open(library, as: Device.ofInstall(keptIn: own, name: "other"))
            @MainActor func markElsewhere(_ isSet: Bool) async throws {
                _ = try await other.refresh()
                _ = try other.mark(["漫畫"], asSets: isSet)
                model.perform(.refresh)
                await model.finishWork()
            }
            @MainActor func covers() -> Set<PhotoPath> { Set(model.grid.stacks.keys) }
            var isMoving = true
            model.isGridMoving = { isMoving }

            let before = model.grid
            try await markElsewhere(true)
            #expect(covers().isEmpty && model.grid.sections == before.sections)
            // What the person does counts at once, and with it what has come.
            model.choose(.makeSet, on: .folder("短"))
            #expect(covers() == ["漫畫/1.png", "短/1.png"])
            await model.finishWork()

            try await markElsewhere(false)
            #expect(covers() == ["漫畫/1.png", "短/1.png"])
            isMoving = false
            for _ in 0..<100 where covers().count != 1 { try await Task.sleep(for: .milliseconds(50)) }
            #expect(covers() == ["短/1.png"])
        }
    }

    // MARK: - Random checks

    /// What the grid has, by a rule that is as short as the spec and slow.
    private func rule(_ photos: [PhotoItem], shown: [PhotoItem], _ look: Look) -> [[PhotoPath]] {
        let byName = shown.sorted { $0.photo.filename.localizedStandardCompare($1.photo.filename) == .orderedAscending }
        return photos.compactMap { item in
            let folder = item.photo.folder
            guard look.stacksSets, look.sets.contains(folder) else { return [item.photo] }
            let pages = byName.filter { page in
                page.photo.folder == folder && photos.contains { $0.photo == page.photo }
            }
            return pages.first?.photo == item.photo ? pages.map(\.photo) : nil
        }
    }

    @Test func standsWhereTheRuleSays() {
        let folders = ["", "漫畫", "漫畫/附錄", "旅行"]
        var stacks = 0
        for seed in 0..<400 {
            var lot = Lot(state: UInt64(seed))
            let items = (0..<lot.number(0...30)).map { number in
                let photo = PhotoPath(folder: folders.randomElement(using: &lot) ?? "", filename: "IMG \(number).png")
                let time = LocalTime(
                    year: 2026, month: lot.number(1...3), day: lot.number(1...3), hour: 0, minute: 0, second: 0)
                let tags: [TagPath] = [[], [secret], ["地點|京都"]].randomElement(using: &lot) ?? []
                return PhotoItem(
                    photo: photo, files: [photo.filename], kind: .photo, format: "png", size: number, contents: .read,
                    taken: lot.number(0...4) == 0 ? nil : DateTaken(time: time, source: .photo),
                    record: .values(RecordValues(tags: tags, title: "", rating: lot.number(0...5))))
            }
            let shown = ShownPhotos(
                SortedPhotos(PhotoList(items: items), locale: locale), tagList: TagList(), leavingOut: [secret],
                locale: locale)
            let found: [Bool]? = lot.number(0...1) == 0 ? nil : shown.items.map { _ in lot.number(0...3) != 0 }
            for key in PhotoOrder.Key.allCases {
                let look = Look(
                    order: PhotoOrder(key, ascending: .random(using: &lot)), size: lot.number(0...4),
                    withSubfolders: .random(using: &lot), hidesRestricted: true,
                    sets: Set(folders.dropFirst().filter { _ in lot.number(0...2) != 0 }),
                    stacksSets: lot.number(0...4) != 0)
                for place in [.allPhotos, .untagged, .unfiled, .folder("漫畫"), .folder("旅行")] as [Place] {
                    let at = look.at(place)
                    let photos = shown.photos(
                        at: place, in: at.order, withSubfolders: at.withSubfolders, found: found)
                    let expected = rule(photos, shown: shown.items, at)
                    let grid = shown.inGrid(of: place, look, found: found)
                    #expect(grid.items.map { grid.pages(of: $0.photo) } == expected, "seed \(seed), \(place), \(key)")
                    #expect(grid.count == photos.count && shown.hasAll(of: grid), "seed \(seed)")
                    #expect(grid.stacks.count == expected.count { $0.count > 1 }, "seed \(seed)")
                    #expect(!grid.items.contains { grid.pages(of: $0.photo).contains { shown.item($0) == nil } })
                    stacks += grid.stacks.count

                    let drawn = Grid(place, photos: grid, in: shown, look, wanted: nil)
                    let covers = drawn.covers(of: photos.map(\.photo))
                    #expect(
                        covers
                            == Dictionary(
                                uniqueKeysWithValues: expected.filter { $0.count > 1 }.flatMap { pages in
                                    pages.map { ($0, pages[0]) }
                                }))

                    let order = GridOrder(grid)
                    for (index, pages) in expected.enumerated() {
                        #expect(pages.allSatisfy { order.places[$0] == index && order.pages(with: $0) == pages })
                    }
                    let sections = drawn.sections
                    #expect(sections.flatMap(\.items) == grid.items)
                    if at.period != nil {
                        let numbers = sections.compactMap { $0.label.flatMap { Int($0.count.dropLast(2)) } }
                        #expect(numbers.reduce(0, +) == photos.count, "seed \(seed), \(place)")
                    }
                }
            }
        }
        // It has found some.
        #expect(stacks > 1000)
    }

    /// Whatever a person does one after another, a stack is selected as a whole or not at all, and nothing that the screen has
    /// is hidden.
    @Test(arguments: [Surroundings.Device.mac, .iPad])
    func keepsWhatIsSelectedWhole(device: Surroundings.Device) async throws {
        var (stacks, whole) = (0, 0)
        for seed in 0..<4 {
            let seen = try await doesWhatAPersonCan(device, seed)
            (stacks, whole) = (stacks + seen.stacks, whole + seen.whole)
        }
        // There were some, and some were selected.
        #expect(stacks > 100 && whole > 30, "\(stacks) stacks, \(whole) of them selected")
    }

    /// - Returns: How many stacks the grids had after each step, and how many of them were selected.
    private func doesWhatAPersonCan(
        _ device: Surroundings.Device, _ seed: Int
    ) async throws -> (stacks: Int, whole: Int) {
        let files = [
            "秘密/a.png", "秘密/c.png", "漫畫/1.png", "漫畫/2.png", "漫畫/3.png", "漫畫/4.png", "漫畫/附錄/1.png",
            "漫畫/附錄/2.png", "x.png", "y.png",
        ]
        var (stacks, whole) = (0, 0)
        try await withLibrary(device, more: files) { model, _ in
            var lot = Lot(state: UInt64(100 + seed))
            var done: [String] = []
            for step in 0..<250 {
                let photos = model.grid.sections.flatMap(\.items).map(\.photo)
                let photo = photos.randomElement(using: &lot)
                let keys = [[], .command, .shift, [.command, .shift]].randomElement(using: &lot) ?? SelectionKeys()
                let name: String
                switch lot.number(0...15) {
                case 0:
                    let folder = ["秘密", "漫畫", "漫畫/附錄"].randomElement(using: &lot) ?? ""
                    name = "a set, \(folder)"
                    model.choose(lot.number(0...3) != 0 ? .makeSet : .endSet, on: .folder(folder))
                case 1:
                    name = "the stacks"
                    model.perform(.stackSets)
                case 2:
                    name = "the private photos"
                    model.perform(.hideRestricted)
                case 3:
                    let places: [Place] = [.allPhotos, .allPhotos, .untagged, .folder("漫畫"), .folder("秘密")]
                    let place = places.randomElement(using: &lot)
                    name = "a place"
                    if let place { model.show(place) }
                case 4:
                    name = "another order"
                    model.sort(by: PhotoOrder.Key.allCases.randomElement(using: &lot) ?? .taken)
                case 5:
                    name = "all"
                    model.perform(.selectAll)
                case 6:
                    name = "a frame"
                    model.frame(touches: photos.filter { _ in lot.number(0...2) == 0 }, with: keys)
                    if Bool.random(using: &lot) { model.endFrame() }
                case 7, 8, 9:
                    name = "an arrow"
                    let direction = [AppModel.Direction.left, .right, .up, .down].randomElement(using: &lot)
                    if let direction { model.moveSelection(direction, extends: Bool.random(using: &lot)) }
                case 10 where photo != nil:
                    name = "two fingers"
                    model.pinch(to: Double.random(in: 0.5...2, using: &lot), around: photo)
                    if Bool.random(using: &lot) { model.endPinch() }
                case 11 where photo != nil && model.viewer == nil:
                    name = "a drag"
                    if let photo {
                        let dragged = model.photosToDrag(from: photo).photos
                        #expect(Set(dragged).isSuperset(of: model.grid.stacks[photo]?.pages ?? [photo]))
                    }
                case 12 where model.viewer == nil && photo != nil:
                    name = "opened"
                    if let photo { model.view(photo) }
                case 12, 13:
                    name = "back"
                    model.perform(.back)
                default:
                    name = "a press"
                    if let photo { model.press(photo, with: keys) }
                }
                done.append(name)
                if lot.number(0...9) == 0 { await model.finishWork() }

                let grid = model.grid
                let cells = grid.sections.flatMap(\.items).map(\.photo)
                let pages = cells.flatMap { grid.stacks[$0]?.pages ?? [$0] }
                let after = Comment(rawValue: "\(device), seed \(seed), step \(step) after \(done.suffix(4))")
                #expect(Set(pages).count == pages.count && Set(grid.stacks.keys).isSubset(of: cells), after)
                #expect(model.selection.isSubset(of: pages), after)
                for stack in grid.stacks.values {
                    let selected = model.selection.intersection(stack.pages).count
                    #expect(selected == 0 || selected == stack.pages.count, after)
                    if selected > 0 { whole += 1 }
                }
                stacks += grid.stacks.count
                #expect(model.selected.map { cells.contains($0) && model.selection.contains($0) } ?? true, after)
                #expect((model.selected == nil) == model.selection.isEmpty, after)
                if model.state(of: .hideRestricted).isOn == true {
                    #expect(
                        !pages.contains("秘密/b.png")
                            && !grid.stacks.values.contains { $0.total == 4 && $0.name.contains("秘密") }, after)
                }
                for photo in cells { #expect(model.cell(of: photo, in: grid, size: 2) != nil, after) }
            }
        }
        return (stacks, whole)
    }
}
