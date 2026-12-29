import Foundation
import PhotocaseAppModel
import PhotocaseCore
import Testing

// MARK: - Sets that stand in the grid as one

extension TestApp {
    /// What stands in the grid, one after another: a photo as its path, such as `a.png`, and a stack as the name of its folder
    /// and what it says of its number, such as `第一話 3 頁`. Empty while the main part shows something else.
    var things: [String] {
        let stacks = model.grid.stacks
        let photos = photos
        #expect(Set(stacks.keys.map(\.path)).isSubset(of: photos), "a stack that is not in the grid")
        return photos.map { path in stacks[PhotoPath(path)].map { Self.text($0, of: path) } ?? path }
    }

    private static func text(_ stack: PhotoStack, of cover: String) -> String {
        guard case .folder(let folder) = stack.place else { return "\(stack.place)" }
        let name = PhotoPath(folder).filename
        #expect(stack.pages.first?.path == cover && stack.pages.count > 1, "\(stack)")
        #expect(stack.pages.allSatisfy { $0.folder == folder }, "\(stack)")
        #expect(stack.name == "套圖 \(name)，\(stack.count)")
        return "\(name) \(stack.count)"
    }

    /// The names of the pages of the stack with this cover, such as `1 2 10`, or nil where it is no stack.
    func pages(of cover: PhotoPath) -> String? {
        model.grid.stacks[cover].map { stack in
            stack.pages.map { String($0.filename.prefix { $0 != "." }) }.joined(separator: " ")
        }
    }

    /// The names of the selected photos, sorted, such as `1 2 a`, also of those that are in a stack. The keys go on from something
    /// that is in the grid.
    var chosen: String {
        #expect(model.selected.map { photos.contains($0.path) } ?? model.selection.isEmpty)
        return model.selection.map { String($0.filename.prefix { $0 != "." }) }.sorted().joined(separator: " ")
    }

    /// What the menu `排序` offers for sets, for the folder that is open.
    var openFolderLines: [String] { model.setMenu.map(\.title) }

    /// Chooses one of these lines.
    func chooseInOpenFolder(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let line = try #require(model.setMenu.first { $0.title == title }, sourceLocation: sourceLocation)
        model.choose(line.action, on: try #require(model.places.last, sourceLocation: sourceLocation))
    }

    /// What the menu on a photo or a stack offers.
    func photoMenu(on photo: PhotoPath) -> [String] { model.menu(on: photo).map(\.title) }
}

extension TestFolder {
    /// Makes a library in which `漫畫`, with the pages `1`, `2`, and so on, is a set, beside other photos such as `a b`.
    func makeLibrary(
        pages count: Int = 3, beside names: String, restricted: [TagPath] = [], photos: [PhotoPath: [TagPath]] = [:]
    ) throws {
        for page in 1...count { try image("漫畫/\(page).png", width: 60 + page) }
        for name in names.split(separator: " ") { try image("\(name).png") }
        try makeLibrary(tags: restricted, restricted: restricted, photos: photos)
        try mark(["漫畫"], at: at("08:45"))
    }
}
