import PhotocaseCore

// Giving photos a heart, and taking it away (EDITING-19.1).

extension AppModel {
    /// Gives a heart to each of the photos that has none, or takes it away from all where every one has it.
    func changeHearts(of photos: [PhotoPath]) {
        guard let open else { return }
        let gives = !areFavorite(photos)
        let (known, notKnown) = known(photos, in: open)
        let new = known.filter { $0.record.values.isFavorite != gives }.map(\.photo)
        leaveOut(
            notKnown,
            gives
                ? text("有 \(notKnown.count) 張照片讀不到標籤，所以沒有加入喜好項目。")
                : text("有 \(notKnown.count) 張照片讀不到標籤，所以沒有從喜好項目中移除。"),
            in: open)
        if new.count > 1 {
            open.change(together: new.map { ($0, [.favorite(gives)]) })
        } else if let photo = new.first {
            // As a star is saved: several are only once the whole library is up to date, which takes a while.
            open.change(photo, .favorite(gives))
        }
        showPhotos()
        noteUnsaved()
        showTexts()
    }

    /// Whether every one of the photos has a heart, as the person sees them.
    func areFavorite(_ photos: some Collection<PhotoPath>) -> Bool {
        !photos.isEmpty && photos.allSatisfy { shown?.item($0)?.record.values.isFavorite == true }
    }

    /// Finds out which of the two the command does, for the photos that it is about now.
    func showAreFavorite() {
        let new = viewer.map { areFavorite([$0.photo]) } ?? areFavorite(selection)
        if new != areFavorite { areFavorite = new }
    }
}
