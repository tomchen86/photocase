import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What stands around an open photo on an iPhone and an iPad.
@Suite @MainActor struct OpenPhotoPageTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder(named: "旅遊")
    }

    private func open(
        _ device: Surroundings.Device, now: Date = Date(), inTheCloud: Set<String> = []
    ) async throws -> TestApp {
        let app = try TestApp(device, now: now)
        app.drive.setNotDownloaded(inTheCloud)
        try await app.addSorted(folder)
        return app
    }

    /// A moment where the device is, whatever calendar it uses.
    private func moment(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return try #require(Calendar(identifier: .gregorian).date(from: parts))
    }

    // MARK: - The day

    @Test(arguments: [Surroundings.Device.iPhone, .iPad])
    func VIEWER_35_1_saysWhenAPhotoWasTaken(device: Surroundings.Device) async throws {
        try folder.photo("a.png", taken: "2026:08:14 23:30:05")
        try folder.photo("b.png", taken: "2025:08:14 23:30:05")
        try folder.image("c.png")
        let changed = try moment(2026, 8, 2, 12, 0)
        let file = folder.url.appendingPathComponent("c.png").path
        try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: file)
        try folder.photo("d.png", taken: "2026:07:01 08:15:00")
        try folder.makeLibrary()
        let app = try await open(device, now: moment(2026, 12, 29, 12, 0), inTheCloud: ["d.png"])

        #expect(try app.view("a.png").day?.day == "8月14日")
        #expect(app.model.viewer?.day?.time?.contains("11:30") == true)
        // The same time as in the details, and only the year is left out.
        func isInDetails(_ year: String) throws -> Bool {
            let day = try #require(app.model.viewer?.day)
            return try app.details()[.date]?.text == "\(year)\(day.day) \(day.time ?? "")"
        }
        #expect(try isInDetails("2026年"))

        app.model.perform(.next)
        #expect(app.model.viewer?.day?.day == "2025年8月14日")
        #expect(try isInDetails(""))

        app.model.perform(.next)
        #expect(app.model.viewer?.day == PhotoDay(day: "8月2日", time: "檔案的修改時間"))

        app.model.perform(.next)
        #expect(app.viewed == "d.png")
        #expect(app.model.viewer?.day == PhotoDay(day: "沒有拍攝時間"))
        #expect(try await app.wait { app.downloads.underWay == ["d.png"] })
        app.downloads.arrive()
        #expect(try await app.wait { app.model.viewer?.day?.day == "7月1日" })
        #expect(app.model.viewer?.day?.time?.contains("8:15") == true)
    }

    @Test func VIEWER_35_1_saysTheYearOnceItIsOver() async throws {
        try folder.photo("a.png", taken: "2026:08:14 23:30:05")
        try folder.makeLibrary()
        let app = try await open(.iPhone, now: moment(2027, 1, 1, 0, 30))

        #expect(try app.view("a.png").day?.day == "2026年8月14日")
    }

    @Test func VIEWER_35_1_goesAtOnceWithAPhotoThatIsMadePrivate() async throws {
        try folder.photo("a.png", taken: "2026:03:05 08:15:00")
        try folder.photo("b.png", taken: "2026:08:14 23:30:05", .blue)
        try folder.makeLibrary()
        let app = try await open(.iPhone, now: moment(2026, 12, 29, 12, 0))
        await app.perform(.hideRestricted)
        #expect(try app.view("a.png").day?.day == "3月5日")

        app.model.choose(.makePrivate, on: "a.png")

        let log = ScreenLog(app.model)
        #expect(app.model.viewer?.day?.day == "8月14日")
        await app.model.finishWork()
        #expect(!log.screens.contains { $0.names("3月5日") })
    }

    // MARK: - The tags

    @Test(arguments: [Surroundings.Device.iPhone, .iPad])
    func VIEWER_36_1_leadsToTheTags(device: Surroundings.Device) async throws {
        try folder.image("a.png")
        try folder.makeLibrary()
        let app = try await open(device)
        try app.view("a.png")
        let state = app.model.state(of: .tags)
        #expect(state.title == "標籤")
        #expect(state.key == nil)
        #expect(!state.help.isEmpty && state.help != state.title)
        #expect(state.isEnabled)

        app.model.perform(.tags)
        #expect(app.model.viewer?.details != nil)
        #expect(app.model.viewer?.typing == .tag)
        app.model.typeTag("海邊")
        app.model.addTypedTag()
        await app.model.finishWork()
        #expect(try folder.library(as: nil).values(of: "a.png")?.tags == ["海邊"])

        app.model.beginTyping(.title)
        app.model.type("清水寺")
        app.model.perform(.tags)
        #expect(app.model.viewer?.details != nil)
        #expect(app.model.viewer?.typing == .tag)
        await app.model.finishWork()
        #expect(try folder.library(as: nil).values(of: "a.png")?.title == "清水寺")
    }

    @Test func VIEWER_36_1_isOfNoUseElsewhere() async throws {
        try folder.image("旅行/a.png")
        try folder.image("z.png")
        try folder.makeLibrary()
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")
        let app = try await open(.iPhone)
        #expect(!app.model.state(of: .tags).isEnabled)

        try app.view("旅行/a.png")
        #expect(!app.model.state(of: .tags).isEnabled)
        app.model.perform(.tags)
        #expect(app.model.viewer?.details == nil)
        app.model.perform(.next)
        #expect(app.viewed == "z.png")
        #expect(app.model.state(of: .tags).isEnabled)

        let mac = try await open(.mac)
        try mac.view("z.png")
        #expect(!mac.model.state(of: .tags).isEnabled)
    }

    // MARK: - Several photos

    @Test(arguments: [Surroundings.Device.iPhone, .iPad])
    func SELECTION_17_1_offersWhatTheMenuOnSeveralHas(device: Surroundings.Device) async throws {
        let app = try await TestApp.withPhotos("a b c", in: folder, on: device)
        #expect(app.model.selectionMenu.isEmpty)
        app.model.perform(.select)
        #expect(app.model.selectionMenu.isEmpty)

        app.model.press("c.png")
        let one = app.model.selectionMenu
        #expect(Set(one.map(\.title)).isSuperset(of: ["拷貝", "設為私密"]))
        #expect(one.allSatisfy { $0.files.map(\.lastPathComponent) == ["c.png"] })

        app.model.press("a.png")
        let two = app.model.selectionMenu
        #expect(two.map(\.title) == app.model.menu(on: "a.png").map(\.title).filter { $0 != "分享…" })
        #expect(two.allSatisfy { $0.files.map(\.lastPathComponent) == ["a.png", "c.png"] })
        #expect(one.map(\.title) == two.map(\.title))
        #expect(Set(two.map(\.title)).isDisjoint(with: ["打開", "在資料夾中顯示", "分享…"]))

        app.model.perform(.select)
        #expect(app.model.selectionMenu.isEmpty)
    }

    /// As a view has it, which asks again only when the model tells that the answer changes.
    @Test func SELECTION_17_1_saysAtOnceThatTheyArePrivate() async throws {
        let app = try await TestApp.withPhotos("a b", in: folder, on: .iPhone)
        try app.select("a b")
        let menu = DrawnSelectionMenu(app.model)
        #expect(menu.titles.contains("設為私密"))
        try folder.setReplaceable(settingsFile, false)
        defer { try? folder.setReplaceable(settingsFile, true) }

        app.model.choose(.makePrivate, on: "a.png")

        #expect(try await app.wait { app.model.notice?.text.contains("還沒有存好") == true })
        #expect(menu.titles.contains("取消私密") && !menu.titles.contains("設為私密"))
    }
}

@MainActor private final class DrawnSelectionMenu {
    private(set) var titles: [String] = []
    private let model: AppModel

    init(_ model: AppModel) {
        self.model = model
        draw()
    }

    private func draw() {
        withObservationTracking {
            titles = model.selectionMenu.map(\.title)
        } onChange: { [weak self] in
            Task { @MainActor in self?.draw() }
        }
    }
}
