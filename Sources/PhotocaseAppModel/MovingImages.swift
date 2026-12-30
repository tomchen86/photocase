import PhotocaseCore

// Which animated images play in the grid (BROWSE-84.1).

extension AppModel {
    private static let most = 6

    /// A cell can leave and come back between two reports of what is on the screen.
    public func noLongerSees(_ photo: PhotoPath) {
        guard kept.playsAnimated == true else { return }
        seen.removeAll { $0 == photo }
        foundInGrid[photo] = nil
        lookingAtGrid?.remove(photo)
        if moving.contains(photo) { moving.remove(photo) }
    }

    /// Chooses the images that play, after anything has changed on which they depend.
    func playInGrid() {
        guard kept.playsAnimated == true else {
            if !moving.isEmpty { moving = [] }
            if !foundInGrid.isEmpty { foundInGrid = [:] }
            lookingAtGrid?.removeAll()
            return
        }
        let isStill =
            layout.size < 2 || isChangingSize || fingers != nil || savesPower || reducesMotion
            || viewer != nil || !isWindowVisible
        let images =
            isStill
            ? []
            : seen.compactMap { photo -> PhotoItem? in
                guard cellFiles.animation(of: photo) != nil, gridOrder.cell(of: photo) == photo,
                    grid.stacks[photo] == nil, let item = shown?.item(photo), item.kind == .animated
                else { return nil }
                return item
            }
        let new = Set(images.filter { mayDraw($0, foundInGrid[$0.photo]) }.prefix(Self.most).map(\.photo))
        if new != moving { moving = new }

        // An image that comes back on the screen is looked at once more, even if the last look has not ended.
        let photos = checksFiles ? Set(images.map(\.photo)) : []
        foundInGrid = foundInGrid.filter { photos.contains($0.key) }
        lookingAtGrid?.formIntersection(photos)
        guard checksFiles, lookingAtGrid == nil, let library = open?.library else { return }
        let unknown = images.filter { foundInGrid[$0.photo] == nil }
        guard !unknown.isEmpty else { return }
        lookingAtGrid = Set(unknown.map(\.photo))
        work.begin()
        Task {
            let wanted = unknown.filter { lookingAtGrid?.contains($0.photo) == true }
            let found = await Self.look(at: wanted, in: library)
            for photo in lookingAtGrid ?? [] { foundInGrid[photo] = found[photo] }
            lookingAtGrid = nil
            playInGrid()
            work.end()
        }
    }

    /// In another place each image is read anew, and can be another file since the last look.
    func forgetFilesInGrid() {
        lookingAtGrid?.removeAll()
        foundInGrid = [:]
    }

    /// A new list, also part of one, can tell of other files than the last look found.
    func lookAtGridAgain() {
        lookingAtGrid?.removeAll()
        foundInGrid = foundInGrid.filter { shown?.item($0.key)?.isStill($0.value) == true }
    }
}
