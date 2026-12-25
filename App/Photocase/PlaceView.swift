import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// One of the places of `AppModel.places`, or what is there while nothing of the library can be shown.
struct PlaceView: View {
    let model: AppModel
    let picker: FolderPicker
    let index: Int
    @Binding var renamedLine: TagPath?
    @State private var width = 0.0
    /// What it showed last. It stays while the place that a person has just left slides away.
    @State private var last: (place: Place, title: String)?
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private var grid: Grid? {
        index < model.grids.count ? model.grids[index] : nil
    }

    private var place: Place? {
        index < model.places.count ? model.places[index] : nil
    }

    /// Also on its way out.
    private var shownPlace: Place? { place ?? last?.place }

    /// The page of All Tags that is shown here. On a Mac that is the open category, beside all of them.
    private var tagPlace: Place? {
        guard let shownPlace, shownPlace == .allTags || shownPlace.isBesideCategories else { return nil }
        #if os(macOS)
            let next = index + 1
            if next < model.places.count, model.places[next].isBesideCategories { return model.places[next] }
        #endif
        return shownPlace
    }

    private var title: String {
        if let grid { return grid.title }
        // A place that is hidden now is not named any more, not even on its way out.
        return last.flatMap { model.isThere($0.place) ? $0.title : nil } ?? ""
    }

    private var isCompact: Bool {
        #if os(iOS)
            sizeClass == .compact
        #else
            false
        #endif
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: {
                width = $0
            }
            .onChange(of: width) { model.fit(width: width, isCompact: isCompact) }
            .onChange(of: isCompact) { model.fit(width: width, isCompact: isCompact) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Messages(model: model) }
            .onChange(of: grid?.title, initial: true) {
                if let place, let grid { last = (place, grid.title) }
            }
            .navigationTitle(Text(verbatim: title))
            .navigationSubtitle(Text(verbatim: grid?.path ?? ""))
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #else
                // The app's own is there at every place, and tells what it does and its key.
                .navigationBarBackButtonHidden()
            #endif
            .toolbar {
                #if os(macOS)
                    ToolbarItem(placement: .navigation) {
                        CommandButton(model: model, command: .back, symbol: "chevron.backward")
                    }
                #endif
                if let tagPlace {
                    ToolbarItemGroup(placement: .primaryAction) {
                        TagTools(model: model, picker: picker, place: tagPlace)
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) { SortMenu(model: model) }
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch model.main {
        case .noLibrary:
            ContentUnavailableView {
                Label("還沒有照片庫", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("照片庫就是一個放照片的資料夾，可以加入好幾個。照片留在原來的地方，不會搬動，也不會更動。")
            } actions: {
                CommandButton(model: model, command: .addLibrary) { picker.open(to: .add) }
                    .buttonStyle(.borderedProminent)
            }
        case .reading(let text):
            ContentUnavailableView {
                ProgressView()
            } description: {
                Text(verbatim: text)
            }
        case .unavailable(let text):
            unavailable(text)
        case .photos, .allTags:
            if let tagPlace {
                #if os(macOS)
                    TagColumns(model: model, open: tagPlace, renamedLine: $renamedLine)
                #else
                    TagLevel(model: model, place: tagPlace, index: index)
                #endif
            } else {
                PhotoGrid(model: model, index: index)
                    .ignoresSafeArea(edges: .vertical)
                    .overlay {
                        if let grid, grid.inside.isEmpty, let text = grid.emptyText {
                            ContentUnavailableView {
                                Label("沒有照片", systemImage: "photo")
                            } description: {
                                Text(verbatim: text)
                            }
                            .allowsHitTesting(false)
                        }
                    }
            }
        }
    }

    private func unavailable(_ text: String) -> some View {
        // It scrolls where the text is larger than the screen.
        ViewThatFits(in: .vertical) {
            explanation(text)
            ScrollView { explanation(text) }
        }
    }

    private func explanation(_ text: String) -> some View {
        ContentUnavailableView {
            Label("現在看不到照片", systemImage: "exclamationmark.triangle")
        } description: {
            Text(verbatim: text)
        } actions: {
            Button("再試一次") { model.tryAgain() }
                .buttonStyle(.borderedProminent)
                .help("再打開這個照片庫一次")
            if model.canOpenWithoutFile {
                Button("不等它就打開") { model.openWithoutFile() }
                    .help("不等缺少的那個檔案，現在就打開這個照片庫")
            }
            if let library = model.libraries.first(where: \.isOpen) {
                Button("找出資料夾…") { picker.open(to: .locate(library.id)) }
                    .help("選這個照片庫的資料夾現在的位置")
                RemoveLibrary(model: model)
            }
        }
    }
}

/// What takes long, and what went wrong.
struct Messages: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            if let activity = model.activity {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(verbatim: activity.text).monospacedDigit()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect()
                .accessibilityElement(children: .combine)
            }
            if let notice = model.notice {
                // Side by side where there is room.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { parts(of: notice) }.fixedSize()
                    VStack(alignment: .leading, spacing: 10) { parts(of: notice) }
                }
                .padding(14)
                .glassEffect(in: .rect(cornerRadius: 18))
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder private func parts(of notice: Notice) -> some View {
        ViewThatFits(in: .vertical) {
            words(of: notice)
            ScrollView { words(of: notice) }.frame(maxHeight: 220)
        }
        if notice.offersToTryAgain {
            Button("再試一次") { model.tryAgain() }
                .help("把剛才沒有完成的事再做一次")
        }
    }

    private func words(of notice: Notice) -> some View {
        Label {
            Text(verbatim: notice.text)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}
