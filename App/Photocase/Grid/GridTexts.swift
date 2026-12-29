import PhotocaseAppModel
import SwiftUI

/// The label of a section, above its photos.
struct GridLabel: View {
    let label: GridSection.Label
    let margin: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: label.date).font(.headline)
            Text(verbatim: label.count).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(EdgeInsets(top: 14, leading: margin, bottom: 10, trailing: margin))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// What stands above the photos that are under the folders.
struct GridTitle: View {
    let text: String
    let margin: CGFloat

    var body: some View {
        Text(verbatim: text)
            .font(.title3.weight(.semibold))
            .padding(EdgeInsets(top: 14, leading: margin, bottom: 10, trailing: margin))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The name of a place, as large as the system draws that of a tab.
struct GridName: View {
    let name: String
    let detail: String?
    let margin: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name).font(.largeTitle.bold())
            if let detail { Text(verbatim: detail).font(.subheadline.weight(.semibold)).monospacedDigit() }
        }
        .padding(EdgeInsets(top: 4, leading: margin, bottom: 14, trailing: margin))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Why there is no photo under the folders.
struct GridNote: View {
    let text: String
    let margin: CGFloat

    var body: some View {
        Text(verbatim: text)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .padding(.horizontal, margin + 8)
    }
}

/// A folder, a category, or a tag above the photos, with its newest photo.
struct PlaceTile: View {
    let model: AppModel
    let row: PlaceRow
    @State private var read: (file: URL, image: CGImage)?

    struct Caption: View {
        let title: String
        let count: Int

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text("\(count) 張").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.top, 6)
        }
    }

    var body: some View {
        // Asked each time: a cover that is hidden now has none.
        let file = row.cover.flatMap { model.cell(of: $0.photo) }?.thumbnail
        Button {
            model.enter(row.place)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                picture(file).clipShape(.rect(cornerRadius: 10))
                    .overlay(alignment: .topLeading) { mark }
                Caption(title: row.title, count: row.count ?? 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu { PlaceMenu(model: model, place: row.place) }
        .help(Text(verbatim: row.help))
        .task(id: file) {
            guard let file, let image = await Thumbnails.shared.image(file) else { return }
            read = (file, image)
        }
    }

    private func picture(_ file: URL?) -> some View {
        Rectangle().fill(.quaternary).aspectRatio(1, contentMode: .fit).overlay {
            if let file, let image = read?.file == file ? read?.image : Thumbnails.shared.known(file) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: row.symbol).font(.largeTitle).foregroundStyle(.secondary)
            }
        }
    }

    /// What a folder is needs no mark, but that it is a set does: the picture is where its symbol would be.
    @ViewBuilder private var mark: some View {
        let isTag = if case .tag = row.place { true } else { false }
        if isTag || row.symbol == PlaceRow.symbolOfSet {
            Image(systemName: row.symbol).symbolVariant(.fill).font(.caption).foregroundStyle(.white)
                .padding(6).background(Color(named: row.color), in: .circle).padding(6)
        }
    }
}
