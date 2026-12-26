import PhotocaseCore

// Which animated images play in the grid (BROWSE-18.2).

extension AppModel {
    private static let most = 6

    /// These photos are on the screen in the grid, the one nearest the middle first.
    public func see(_ photos: [PhotoPath]) {
        guard photos != seen else { return }
        seen = photos
        playInGrid()
    }

    /// Chooses the images that play, after anything has changed on which they depend.
    func playInGrid() {
        let isStill = layout.size < 2 || savesPower || reducesMotion || viewer != nil
        let images = isStill ? [] : seen.compactMap { cellFiles[$0].animation == nil ? nil : shown?.item($0) }
        let new = Set(images.filter { mayDraw($0, foundInGrid[$0.photo]) }.prefix(Self.most).map(\.photo))
        if new != moving { moving = new }

        // An image that comes back on the screen is looked at once more.
        let photos = Set(images.map(\.photo))
        foundInGrid = foundInGrid.filter { photos.contains($0.key) }
        let unknown = images.filter { foundInGrid[$0.photo] == nil }
        guard checksFiles, !isLookingAtGrid, !unknown.isEmpty, let library = open?.library else { return }
        isLookingAtGrid = true
        work.begin()
        Task {
            foundInGrid.merge(await Self.look(at: unknown, in: library)) { $1 }
            isLookingAtGrid = false
            playInGrid()
            work.end()
        }
    }

    /// A refresh has ended: what was found before can be another file than the one of the new list.
    func lookAtGridAgain() {
        foundInGrid = foundInGrid.filter { shown?.item($0.key)?.isStill($0.value) == true }
        playInGrid()
    }
}
