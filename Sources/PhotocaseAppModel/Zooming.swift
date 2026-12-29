import PhotocaseCore

// What is drawn while the size of the thumbnails changes (BROWSE-13.2, BROWSE-55.1, BROWSE-56.1). Not built yet.

extension AppModel {
    /// These photos are on the screen in the grid, the one nearest the middle first.
    public func see(_ photos: [PhotoPath]) { seen = photos }

    /// The photos as they are drawn now, those beneath first.
    public var layers: [GridLayer] { [GridLayer(layout: layout, strength: 1, held: nil)] }
    /// The photo that keeps its place while the size changes, and its column after that.
    public var heldPhoto: PhotoPath? { nil }
    /// How strong everything in the grid is drawn that is no photo, from 0 to 1.
    public var strengthOfTexts: Double { 1 }
    /// Whether what is drawn changes with time, so that `advanceZoom` has to be called before each picture.
    public var isZooming: Bool { false }

    /// So much time has gone by since the last picture.
    public func advanceZoom(by seconds: Double) {}
}
