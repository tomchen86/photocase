import PhotocaseAppModel
import SwiftUI

/// What is known of the open photo. Each line is as high as its text needs, at any size of text.
struct DetailsList: View {
    let model: AppModel
    let rows: [DetailRow]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(rows, id: \.kind) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: row.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        content(of: row)
                    }
                    .accessibilityElement(children: row.places.isEmpty && row.address == nil ? .combine : .contain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }

    @ViewBuilder private func content(of row: DetailRow) -> some View {
        if row.places.isEmpty {
            Text(verbatim: row.text)
                .foregroundStyle(row.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
        }
        ForEach(row.places, id: \.place) { place in
            Button {
                model.follow(place.place)
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: place.title)
                        if let detail = place.detail {
                            Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: place.symbol).foregroundStyle(Color(named: place.color))
                }
                .multilineTextAlignment(.leading)
            }
            .buttonStyle(.bordered)
            .help(Text(verbatim: place.help))
        }
        if let address = row.address {
            Link("打開來源網址", destination: address)
                .help(Text(verbatim: address.absoluteString))
        }
    }
}
