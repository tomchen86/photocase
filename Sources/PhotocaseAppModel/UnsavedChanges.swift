import Foundation
import PhotocaseCore

// What the app says of changes that are not saved, and what it does before they would be lost (EDITING-11.1,
// EDITING-12.1).

extension AppModel {
    /// The one that is open first, and then those that were left with changes that are not saved.
    var openLibraries: [OpenLibrary] { [open].compactMap(\.self) + left }

    /// The first change of which the app says that it is not saved.
    var unsavedChange: (OpenLibrary, UnsavedChange)? {
        openLibraries.lazy.compactMap { [hides = kept.hidesRestricted] library in
            library.changes.unsaved(hiding: hides).first { $0.problem != nil }.map { (library, $0) }
        }.first
    }

    /// The first folders of which the app says that it is not saved whether they are sets.
    var unsavedSets: (OpenLibrary, UnsavedSets)? {
        openLibraries.lazy.compactMap { library in
            library.changes.sets.first { $0.problem != nil }.map { (library, $0) }
        }.first
    }

    // MARK: What the app says

    func words(_ sets: UnsavedSets, of library: OpenLibrary) -> String {
        let (shown, name) = (kept.hidesRestricted ? library.photos(hiding: true) : nil, name(of: library.id))
        func mayName(_ folder: String) -> Bool { !kept.hidesRestricted || shown?.hasPhotos(inFolder: folder) == true }
        let what = words(sets.folders, mayName: sets.folders.allSatisfy(mayName))
        let why = sets.problem?.words(library: name, in: library.library?.folder ?? library.folder) { file in
            !kept.hidesRestricted || shown.mayName(file)
        }
        return (library === open ? text("\(what)的套圖設定還沒有存好。") : text("「\(name)」裡\(what)的套圖設定還沒有存好。"))
            + (why ?? "")
    }

    func words(_ lost: LostFolders) -> String {
        let what = words(lost.folders, mayName: !(kept.hidesRestricted && lost.isHidden))
        return lost.library == open?.id
            ? text("\(what)不見了，或裡面已經沒有照片，套圖設定沒有存下來。")
            : text("「\(name(of: lost.library))」裡\(what)不見了，或裡面已經沒有照片，套圖設定沒有存下來。")
    }

    /// The name of a folder, or how many there are.
    private func words(_ folders: [String], mayName: Bool) -> String {
        folders.count == 1 && mayName
            ? text("「\(PhotoPath(folders[0]).filename)」") : text("\(folders.count) 個資料夾")
    }

    func name(of library: KeptLibrary.ID) -> String {
        kept.libraries.first { $0.id == library }?.name ?? ""
    }

    private func isHidden(_ photo: PhotoPath, in library: OpenLibrary) -> Bool {
        kept.hidesRestricted && library.changes.hidden.contains(photo)
    }

    /// How many photos have a change that was made together with this one, and of which the same is to be said.
    private func count(with change: UnsavedChange, in library: OpenLibrary, where isSo: (UnsavedChange) -> Bool) -> Int
    {
        guard let group = change.group else { return 1 }
        let changes = library.changes.unsaved(hiding: kept.hidesRestricted)
        return Set(changes.filter { $0.group == group && isSo($0) }.map(\.photo)).count
    }

    func words(_ change: UnsavedChange, of library: OpenLibrary) -> String {
        let (photo, isHidden, name) = (change.photo, isHidden(change.photo, in: library), name(of: library.id))
        let count = count(with: change, in: library) { $0.problem != nil }
        let what =
            switch (library === open, isHidden) {
            case (true, _) where count > 1: text("有 \(count) 張照片的更改還沒有存好。")
            case (false, _) where count > 1: text("「\(name)」裡有 \(count) 張照片的更改還沒有存好。")
            case (true, false): text("「\(photo.filename)」的更改還沒有存好。")
            case (true, true): text("有一張照片的更改還沒有存好。")
            case (false, false): text("「\(name)」裡「\(photo.filename)」的更改還沒有存好。")
            case (false, true): text("「\(name)」裡有一張照片的更改還沒有存好。")
            }
        let why = change.problem?.words(library: name, in: library.library?.folder ?? library.folder) { file in
            if file == photo.path { return !isHidden }
            return !kept.hidesRestricted || library.photos(hiding: true).mayName(file)
        }
        return what + (why ?? "")
    }

    /// Gives back what was typed for a photo that is not there any more.
    func words(_ lost: LostPhoto) -> String {
        if kept.hidesRestricted, lost.isHidden { return text("有一張照片已經不在原來的地方，它的更改沒有存下來。") }
        let texts = lost.texts.map { field, words in
            switch field {
            case .title: text("剛才輸入的標題：\(words)")
            case .description: text("剛才輸入的描述：\(words)")
            case .source: text("剛才輸入的來源：\(words)")
            case .tag: ""
            }
        }
        let name = lost.photo.filename
        let what =
            lost.library == open?.id
            ? text("「\(name)」已經不在原來的地方，它的更改沒有存下來。")
            : text("「\(self.name(of: lost.library))」裡的「\(name)」已經不在原來的地方，它的更改沒有存下來。")
        return ([what] + texts).joined(separator: "\n")
    }

    /// A change that waits for the download of a photo, unless the open photo says so itself (EDITING-10.1).
    var waitingForDownload: String? {
        for library in openLibraries {
            for change in library.changes.unsaved(hiding: kept.hidesRestricted) where change.waits == .download {
                if library === open, change.photo == viewer?.photo { continue }
                let count = count(with: change, in: library) { $0.waits == .download }
                if count > 1 { return text("有 \(count) 張照片的更改，下載完才會存好，在那之前請不要關掉 App。") }
                return isHidden(change.photo, in: library)
                    ? text("有一張照片的更改，下載完才會存好，在那之前請不要關掉 App。")
                    : text("「\(change.photo.filename)」的更改，下載完才會存好，在那之前請不要關掉 App。")
            }
        }
        return nil
    }

    // MARK: Before changes would be lost

    /// The person quits the app. Once it may, `quits` is true.
    public func quit() {
        quits = false
        endTyping()
        saveFirst(Wish(.quit))
    }

    func libraries(of wish: Wish) -> [OpenLibrary] {
        switch wish.kind {
        case .remove(let library): openLibraries.filter { $0.id == library }
        case .quit: openLibraries
        case .add, .locate, .make, .beginRecord, .change, .readTemplate, .deleteTemplate, .share, .endPrivate: []
        }
    }

    /// Saves what is not saved before the app does what the person wishes, for five seconds at most.
    func saveFirst(_ wish: Wish) {
        begin(wish)
        for library in libraries(of: wish) { library.saveChangesAgain() }
        goOnWithWish()
        guard self.wish === wish, question == nil else { return }
        Task {
            try? await surroundings.clock.sleep(for: .seconds(5))
            if self.wish === wish, question == nil { ask(about: wish) }
        }
    }

    /// Something was saved, or could not be.
    func goOnWithWish() {
        guard let wish, question == nil else { return }
        switch wish.kind {
        case .quit, .remove: if !libraries(of: wish).contains(where: \.changes.areUnderWay) { ask(about: wish) }
        case .add, .locate, .make, .beginRecord, .change, .readTemplate, .deleteTemplate, .share, .endPrivate: break
        }
    }

    /// What would be lost with these libraries, photos and folders together (EDITING-25.1), or nil where that is nothing.
    private func unsaved(in libraries: [OpenLibrary]) -> String? {
        let photos = libraries.reduce(0) { $0 + $1.changes.unsavedPhotos.count }
        let folders = libraries.reduce(0) { $0 + $1.changes.unsavedFolders.count }
        return switch (photos, folders) {
        case (0, 0): nil
        case (_, 0): text("\(photos) 張照片的更改")
        case (0, _): text("\(folders) 個資料夾的套圖設定")
        default: text("\(photos) 張照片的更改和 \(folders) 個資料夾的套圖設定")
        }
    }

    /// Asks, or quits where nothing would be lost.
    private func ask(about wish: Wish) {
        let unsaved = unsaved(in: libraries(of: wish))
        switch wish.kind {
        case .quit:
            guard let unsaved else {
                begin(nil as Wish?)
                return endApp()
            }
            question = Question(
                title: text("還是要結束嗎？"), text: text("有 \(unsaved)還沒有存好，結束就會失去這些更改。"), agree: text("結束"))
        case .remove(let library):
            let lost = unsaved.map { text("有 \($0)還沒有存好，移除就會失去這些更改。") } ?? ""
            question = Question(
                title: text("把「\(name(of: library))」從清單移除？"), text: lost + text("只會從清單移除，照片庫裡的檔案都不會更動。"),
                agree: text("移除"))
        case .add, .locate, .make, .beginRecord, .change, .readTemplate, .deleteTemplate, .share, .endPrivate: break
        }
    }

    /// Lets the view end the app, once the app's own file says how much is lost by it.
    func endApp() {
        noteUnsaved()
        isQuitting = true
        work.begin()
        Task {
            defer { work.end() }
            await writing?.value
            // A person can have changed one more photo, or folder, just then.
            let isSaved = unsaved(in: openLibraries) == nil
            if losesUnsaved || isSaved { (quits, isQuitting) = (true, false) } else { saveFirst(Wish(.quit)) }
        }
    }
}
