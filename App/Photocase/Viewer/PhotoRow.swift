import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The row of small pictures. The one in its middle is the open one, also while a finger moves it.
struct PhotoRow: View {
    private static let width = 20.0, step = 21.0

    let model: AppModel
    @State private var position = ScrollPosition()
    @State private var room = 0.0
    /// Whether a finger moves it, or it still glides after one.
    @State private var isMoved = false

    var body: some View {
        let photos = model.viewedPhotos
        ScrollView(.horizontal) {
            LazyHStack(spacing: Self.step - Self.width) {
                // By their number, since there can be tens of thousands.
                ForEach(0..<photos.count, id: \.self) { index in
                    if index < photos.count { SmallPhoto(model: model, photo: photos[index], width: Self.width) }
                }
            }
            // So that the first and the last one can come to the middle.
            .padding(.horizontal, max(0, (room - Self.width) / 2))
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(Steps(step: Self.step))
        .scrollPosition($position)
        .onScrollPhaseChange { _, phase in isMoved = phase != .idle && phase != .animating }
        .onScrollGeometryChange(for: Int.self) {
            Int(($0.contentOffset.x / Self.step).rounded())
        } action: { _, index in
            if isMoved, photos.indices.contains(index) { model.jump(to: photos[index]) }
        }
        .onChange(of: model.viewer?.photo, initial: true) { center() }
        .onChange(of: photos.count) { center() }
        .onGeometryChange(for: Double.self) {
            $0.size.width
        } action: {
            room = $0
            // The room beside the first one is made only now.
            Task { center() }
        }
        .frame(height: 34)
    }

    private func center() {
        guard !isMoved, let index = model.viewer.flatMap({ model.viewedPhotos.firstIndex(of: $0.photo) }) else {
            return
        }
        position.scrollTo(x: Double(index) * Self.step)
    }

    /// It comes to rest with a photo in its middle.
    private struct Steps: ScrollTargetBehavior {
        let step: Double
        func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
            target.rect.origin.x = (target.rect.minX / step).rounded() * step
        }
    }
}

private struct SmallPhoto: View {
    let model: AppModel
    let photo: PhotoPath
    let width: Double
    @State private var read: (file: URL, image: CGImage)?

    var body: some View {
        // Nil for one that is hidden now.
        let cell = model.cell(of: photo)
        let isOpen = model.viewer?.photo == photo
        Button {
            model.jump(to: photo)
        } label: {
            Rectangle().fill(.quaternary)
                .overlay {
                    if let file = cell?.thumbnail,
                        let image = read?.file == file ? read?.image : Thumbnails.shared.known(file)
                    {
                        Image(decorative: image, scale: 1).resizable().scaledToFill()
                    } else if let symbol = cell?.placeholder {
                        Image(systemName: symbol).font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: width, height: 28)
                .clipShape(.rect(cornerRadius: 2))
                .overlay {
                    if isOpen { RoundedRectangle(cornerRadius: 3).stroke(.tint, lineWidth: 2.5).padding(-2) }
                }
        }
        .buttonStyle(.plain)
        .zIndex(isOpen ? 1 : 0)
        .help(Text(verbatim: cell?.name ?? ""))
        .accessibilityLabel(Text(verbatim: cell?.name ?? ""))
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .task(id: cell?.thumbnail) {
            guard let file = cell?.thumbnail, let image = await Thumbnails.shared.image(file) else { return }
            read = (file, image)
        }
    }
}
