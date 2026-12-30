import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

/// What each command is called, and what it tells.
@Suite @MainActor struct AppCommandsTests {
    static let names: [Command: (title: String, key: String?)] = [
        .addLibrary: ("加入照片庫…", "⌘O"), .libraryMenu: ("照片庫", nil), .settings: ("設定…", "⌘,"),
        .back: ("返回", "⌘["), .showAllPhotos: ("全部照片", "⌘1"), .showUnfiled: ("未歸檔", "⌘2"),
        .showAllTags: ("所有標籤", "⌘3"), .showUntagged: ("未標籤", "⌘4"), .refresh: ("重新整理", "⌘R"),
        .larger: ("放大縮圖", "⌘+"), .smaller: ("縮小縮圖", "⌘−"), .square: ("以正方形顯示縮圖", nil),
        .playsAnimated: ("播放動圖", nil),
        .includeSubfolders: ("顯示子資料夾中的照片", "⌥⌘S"), .hideRestricted: ("隱藏私密照片", "⇧⌘H"),
        .sortMenu: ("排序", nil), .filter: ("篩選", "⌥⌘F"), .search: ("搜尋", "⌘F"),
    ]

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func BROWSE_33_3_namesEveryCommand(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let folder = try TestFolder(named: "旅遊")
        try folder.makeLibrary()
        try await app.add(folder)

        let tables = [
            Self.names.keys.map(\.self), AppViewerTests.commands.keys.map(\.self),
            EditingTests.commands.keys.map(\.self), AppTagsTests.commands.keys.map(\.self),
            AppTemplatesTests.commands.keys.map(\.self), SelectionTests.commands.keys.map(\.self),
            MakingPrivateTests.commands.keys.map(\.self), FolderOrderTests.commands.keys.map(\.self),
            StacksTests.commands.keys.map(\.self),
            HeartsInTheAppTests.commands.keys.map(\.self), [.tags],
        ]
        #expect(Set(tables.joined()) == Set(Command.allCases))
        for (command, expected) in Self.names {
            let state = app.model.state(of: command)
            #expect(state.title == expected.title)
            #expect(state.key == expected.key, "\(command)")
            #expect(!state.help.isEmpty && state.help != state.title, "\(command)")
            #expect(expected.key.map(state.help.contains) ?? true, "\(command): \(state.help)")
        }
    }

    @Test(arguments: [Surroundings.Device.mac, .iPad, .iPhone])
    func BROWSE_84_1_offersTheSwitchBesideSquare(device: Surroundings.Device) async throws {
        let app = try TestApp(device)
        let first = app.model.state(of: .playsAnimated)
        #expect(first.title == "播放動圖" && first.key == nil && first.isOn == false)
        #expect(!first.help.isEmpty && first.help != first.title)
        #expect(first.isEnabled == app.model.state(of: .square).isEnabled)
        let folder = try TestFolder()
        try folder.image("a.png")
        try folder.makeLibrary()
        try await app.add(folder)
        try app.view("a.png")
        #expect(app.model.state(of: .playsAnimated).isEnabled == app.model.state(of: .square).isEnabled)
        await app.perform(.playsAnimated)
        #expect(app.model.state(of: .playsAnimated).isOn == true)
        await app.perform(.playsAnimated)
        #expect(app.model.state(of: .playsAnimated).isOn == false)
    }

    @Test func BROWSE_33_3_namesTheTagThatAButtonTakesOff() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.makeLibrary(tags: ["分級|限制級"], restricted: ["分級|限制級"])
        try await app.add(folder)
        try await app.openSettings()

        #expect(app.model.settings?.restrictedTags.first?.help.contains("限制級") == true)
    }

    @Test func BROWSE_33_3_offersWhatCanBeDoneWithoutALibrary() async throws {
        let app = try TestApp()
        app.model.start()
        await app.model.finishWork()

        let enabled = Command.allCases.filter { app.model.state(of: $0).isEnabled }
        #expect(
            Set(enabled) == [.addLibrary, .libraryMenu, .larger, .smaller, .square, .playsAnimated, .hideRestricted])
    }

    @Test func BROWSE_33_3_goesToThePlacesOfTheSidebar() async throws {
        let app = try TestApp()
        let folder = try TestFolder(named: "旅遊")
        try folder.makeLibrary()
        try folder.image("a.png")
        try await app.add(folder)

        for (command, place) in [
            (Command.showUnfiled, Place.unfiled), (.showAllTags, .allTags), (.showUntagged, .untagged),
            (.showAllPhotos, .allPhotos),
        ] {
            app.model.perform(command)
            #expect(app.model.places == [place])
        }
    }
}
