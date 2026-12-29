import PhotocaseCore

// Making photos private in one step, and ending that (EDITING-15.1 to EDITING-18.1).

extension AppModel {
    /// Makes the open photo private, or the selected ones, or ends that where all of them are.
    func performMakePrivate() {
        let photos = viewer.map { [$0.photo] } ?? selectedPhotos
        if arePrivate { endPrivate(photos) } else { makePrivate(photos) }
    }

    /// Finds out which of the two the command does, for the photos that it is about now, and also `Command.favorite`.
    func showArePrivate() {
        let new = viewer.map { open?.arePrivate([$0.photo]) } ?? open?.arePrivate(selection)
        if new != arePrivate { arePrivate = new ?? false }
        showAreFavorite()
    }

    func makePrivate(_ photos: [PhotoPath]) {
        guard let open else { return }
        let (known, notKnown) = known(photos, in: open)
        let new = open.tagsToTakeOff(of: known).filter { $0.changes.allSatisfy { $0.file != nil } }.map(\.photo)
        let isFirstTime = !open.areSomePrivate
        leaveOut(notKnown, text("有 \(notKnown.count) 張照片讀不到標籤，所以沒有設為私密。"), in: open)
        if !new.isEmpty { open.makePrivate(new) }
        showPhotos()
        if !new.isEmpty {
            let hides = kept.hidesRestricted
            gone = hides || isFirstTime ? .setPrivate(new.count, isHidden: hides, isFirstTime: isFirstTime) : nil
        }
        noteUnsaved()
        showTexts()
    }

    /// Takes every restricted tag off, unless the app has to ask first, since the app cannot bring one back.
    /// - Parameter agreed: The question to which the person agreed, or nil where there was none.
    func endPrivate(_ photos: [PhotoPath], agreed: Question? = nil) {
        guard let open else { return }
        let (known, notKnown) = known(photos, in: open)
        let takenOff = open.tagsToTakeOff(of: known).filter { !$0.changes.isEmpty }
        let others = takenOff.flatMap { $0.changes.compactMap(\.tagTakenOff) }.distinct.without(open.privateTags)
        if !others.isEmpty {
            let names = others.map { "「\($0.title)」" }.joined()
            let question = Question(
                title: text("拿掉 \(takenOff.count) 張照片的私密標籤？"), text: text("會一起拿掉\(names)。在 App 裡不能還原。"),
                agree: text("拿掉標籤"))
            // Something else can have changed while the person read it.
            guard question == agreed else {
                begin(Wish(.endPrivate(photos)))
                self.question = question
                return
            }
        }
        leaveOut(notKnown, text("有 \(notKnown.count) 張照片讀不到標籤，所以沒有取消私密。"), in: open)
        if !takenOff.isEmpty { open.change(together: takenOff) }
        if case .setPrivate = gone { gone = nil }
        showPhotos()
        noteUnsaved()
        showTexts()
    }

    /// Those of the photos that are shown and whose records are known and can be changed, and the others.
    func known(_ photos: [PhotoPath], in open: OpenLibrary) -> (known: [PhotoItem], notKnown: [PhotoItem]) {
        let items = photos.compactMap { shown?.item($0) }
        let places = items.map { $0.record != .unreadable && open.canChange($0.photo) }
        return (zip(items, places).filter(\.1).map(\.0), zip(items, places).filter { !$0.1 }.map(\.0))
    }

    func leaveOut(_ items: [PhotoItem], _ text: String, in open: OpenLibrary) {
        leftOut = items.isEmpty ? nil : LeftOut(text: text, items: items, library: open)
    }

    // MARK: What the app says

    /// The switch was used (EDITING-17.1, BROWSE-47.1).
    func noteHidingChanged() {
        saysHowToMakePrivate = kept.hidesRestricted && open != nil
        if !kept.hidesRestricted {
            gone = nil
        } else if case .setPrivate(let count, _, _) = gone {
            gone = .setPrivate(count, isHidden: true, isFirstTime: false)
        }
    }

    /// Says how a photo becomes private, in a library that restricts nothing (BROWSE-47.1).
    var noticeOfNoPrivatePhoto: Notice? {
        guard saysHowToMakePrivate, open?.restrictsNothing == true else { return nil }
        let how =
            surroundings.device == .mac
            ? text("在照片上按右鍵，再選「設為私密」，那張照片就會藏起來。") : text("長按一張照片，再選「設為私密」，那張照片就會藏起來。")
        return Notice(text: text("這個照片庫還沒有私密照片。") + how, offersToTryAgain: false, isOfProblem: false)
    }

    /// What was said of the photos that are gone from the screen, or that were made private.
    func notice(of gone: GonePhoto) -> Notice {
        guard case .setPrivate(_, let isHidden, let isFirstTime) = gone else {
            return Notice(text: gone.text, offersToTryAgain: false, isOfProblem: gone.isOfProblem)
        }
        var parts = [isHidden ? gone.text : text("已設為私密。")]
        if isFirstTime {
            parts.append(
                surroundings.device == .mac
                    ? text("只有相匣會藏起來，在 Finder 和其他 App 裡還是看得到。") : text("只有相匣會藏起來，在「檔案」和其他 App 裡還是看得到。"))
        }
        return Notice(
            text: parts.joined(), offersToTryAgain: false, offersToHide: !isHidden, isOfProblem: false)
    }
}

extension OpenLibrary {
    /// The one that `設為私密` gives, with the names that it had, and also as the changes have it that are not saved.
    var privateTags: [TagPath] { ((photos?.privateTags ?? []) + changes.all.compactMap(\.change.privateTag)).distinct }

    /// Whether the library is known to restrict nothing, and will not in a moment.
    var restrictsNothing: Bool { photos?.whileHiding != nil && !restrictsSome }

    var restrictsSome: Bool { !restrictedTags.isEmpty || changes.all.contains { $0.change.privateTag != nil } }

    /// Whether each of the photos is private by its tags, or by those of the files beside it (EDITING-18.1).
    func arePrivate(_ photos: some Collection<PhotoPath>) -> Bool {
        self.photos?.arePrivate(photos, with: changes.all) == true
    }

    /// Whether any photo of the library is.
    var areSomePrivate: Bool { photos?.areSomePrivate(with: changes.all) == true }

    /// For each photo, the changes that take every restricted tag off it and off the files beside it.
    func tagsToTakeOff(of items: [PhotoItem]) -> [(photo: PhotoPath, changes: [PhotoChange])] {
        let changes = Dictionary(grouping: changes.all, by: \.photo)
        return items.map { ($0.photo, photos?.tagsToTakeOff($0, changes[$0.photo] ?? []) ?? []) }
    }

    /// Hides at once what it can, with the tag that the photos will most likely get. The save finds out which one it is.
    func makePrivate(_ new: [PhotoPath]) {
        let shown = photos?.whileShowing
        let tag =
            privateTags.first
            ?? PrivateTag.new(besides: (shown?.categories ?? []).compactMap(\.place.tag)) {
                (shown?.counts.count(.tag($0)) ?? 0) > 0
            }
        change(together: new.map { ($0, [.makePrivate(tag)]) })
    }
}
