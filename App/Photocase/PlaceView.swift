import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// One of the places of `AppModel.places`, or what is there while nothing of the library can be shown.
struct PlaceView: View {
    let model: AppModel
    let picker: FolderPicker
    let behind: GridBehind
    let cursor: SearchCursor
    /// The one that it is in, or nil in a wide window.
    var tab: AppTab?
    let index: Int
    @Binding var renamedLine: TagPath?
    @Environment(\.colorScheme) private var scheme
    @State private var width = 0.0
    /// What the bars cover of the grid, with the row of capsules among them.
    @State private var bars = EdgeInsets()
    @State private var sectionAtTop = SectionAtTop()
    /// How far the camera and the corners of an iPhone that is held sideways reach into it, on each side.
    @State private var camera = CameraRoom()
    /// What it showed last. It stays while the place that a person has just left slides away.
    @State private var last: (place: Place, title: String)?

    /// Whether `AppModel.places` are those of this tab. While they are not, it stays as a place that a person has just left.
    private var isCurrent: Bool { tab == model.tab }

    private var grid: Grid? {
        isCurrent && index < model.grids.count ? model.grids[index] : nil
    }

    private var place: Place? {
        isCurrent && index < model.places.count ? model.places[index] : nil
    }

    /// Also on its way out.
    private var shownPlace: Place? { place ?? last?.place }

    /// The page of All Tags that is shown here. On a Mac that is the open category, beside all of them.
    private var tagPlace: Place? {
        guard let shownPlace, shownPlace.isOfAllTags else { return nil }
        #if os(macOS)
            let next = index + 1
            if next < model.places.count, model.places[next].isBesideCategories { return model.places[next] }
        #endif
        return shownPlace
    }

    /// Whether no other place lies over it. The one below stays as it is, and must open no panel of its own.
    private var isTop: Bool { isCurrent && index == model.places.count - 1 }

    private var title: String {
        #if os(macOS)
            // The open photo has the bar of the window.
            if let photo = model.viewer?.photo, let name = model.drawing(of: photo)?.name { return name }
        #endif
        if let grid {
            // While nothing can be shown, the tab is named all the same.
            return grid.title.isEmpty && index == 0 ? tab?.title ?? "" : grid.title
        }
        // A place that is hidden now is not named any more, not even on its way out.
        return last.flatMap { model.isThere($0.place) ? $0.title : nil } ?? ""
    }

    /// Whether the app draws the band behind the title and the buttons itself (BROWSE-46.3), or in a narrow window what
    /// tones the photos down there (BROWSE-63.1). On a Mac the system has the one of Apple Photos, but it would end above
    /// the row of capsules.
    private var hasOwnBand: Bool {
        #if os(macOS)
            model.filterBar != nil
        #else
            true
        #endif
    }

    /// Whether what goes under the title of a narrow window is there now, so that the title is white.
    private var isOverPhotos: Bool {
        guard tab != nil, tagPlace == nil else { return false }
        switch model.main {
        case .noLibrary, .reading, .unavailable: return false
        // The first photos are there from the first moment on.
        case .photos, .allTags: return sectionAtTop.isUnderTitle ?? (beginsAtEdge && grid?.sections.isEmpty == false)
        }
    }

    /// Whether a tab begins with it. Such a one has its title large in the bar, however far it is scrolled.
    private var isFirstOfTab: Bool { tab != nil && tab != .collections && index == 0 }

    /// The photos of a tab begin at the upper edge of the screen, and those of another place below its name, as in Apple
    /// Photos. The capsules leave no room for either.
    private var beginsAtEdge: Bool { isFirstOfTab && model.filterBar == nil && grid?.inside.isEmpty == true }
    private var hasName: Bool { tab != nil && !isFirstOfTab && model.filterBar == nil && tagPlace == nil }

    private var roomForTitle: Double {
        // An iPhone on its side has more room than a title needs, and its bar begins beside the camera.
        min(300, max(96, width - (isPhone ? 190 : 255) - (model.isSelecting ? 45 : 0)))
    }

    private var isPhone: Bool {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .phone
        #else
            false
        #endif
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CameraRoom.self) { [isPhone] in
                CameraRoom($0, isPhone: isPhone)
            } action: {
                (camera, width) = ($0, $0.width)
            }
            .onChange(of: width) { fit() }
            .onChange(of: isTop) { fit() }
            .safeAreaInset(edge: .bottom, spacing: 0) { Messages(model: model) }
            #if os(iOS)
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    if isTop, model.isSelecting { SelectingBar(model: model) }
                }
            #endif
            #if os(iOS)
                .modifier(RoomForSearchField(isThere: tab == .search))
            #endif
            .onChange(of: grid?.title, initial: true) {
                if let place, let grid { last = (place, grid.title) }
            }
            .navigationTitle(Text(verbatim: title))
            .modifier(
                Subtitle(
                    model: model, grid: isFirstOfTab || hasName && !sectionAtTop.isNameGone ? nil : grid, isTop: isTop,
                    sectionAtTop: sectionAtTop)
            )
            #if os(iOS)
                .toolbarTitleDisplayMode(tab != nil && tagPlace != nil ? .inlineLarge : .inline)
                .toolbar(removing: isFirstOfTab ? .title : nil)
                .toolbar {
                    if isFirstOfTab {
                        ToolbarItem(placement: .topBarLeading) {
                            LargeTitle(name: title, grid: grid, sectionAtTop: sectionAtTop, isOverPhotos: isOverPhotos)
                            // The bar would squeeze it. This is what the buttons leave, on an iPad with those of the
                            // window. With more, the bar leaves out the cross that ends selecting.
                            .frame(width: roomForTitle, alignment: .leading)
                            .allowsHitTesting(false)
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                }
            #else
                // The app's own is there at every place, and tells what it does and its key.
                .navigationBarBackButtonHidden()
            #endif
            .toolbar {
                if hasName, !sectionAtTop.isNameGone {
                    // The grid has it, and the bar has none.
                    ToolbarItem(placement: .principal) { Text(verbatim: "").accessibilityHidden(true) }
                }
                #if os(macOS)
                    ToolbarItem(placement: .navigation) {
                        CommandButton(model: model, command: .back, symbol: "chevron.backward")
                    }
                #endif
                if isPhotoInBar, let photo = model.viewer?.photo {
                    ToolbarItemGroup(placement: .primaryAction) { ViewerButtons(model: model, photo: photo) }
                } else if let tagPlace {
                    ToolbarItemGroup(placement: .primaryAction) {
                        TagTools(model: model, picker: picker, place: tagPlace)
                    }
                } else if tab != .search || model.searchExamples.isEmpty {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if tab != nil {
                            SortMenu(model: model, hasFilter: true)
                        } else {
                            SquareButton(model: model)
                            SortMenu(model: model)
                            FilterButton(model: model)
                        }
                        #if os(iOS)
                            if model.isSelecting { SelectionMenu(model: model) }
                        #endif
                    }
                    #if os(iOS)
                        ToolbarSpacer(placement: .primaryAction)
                        ToolbarItem(placement: .primaryAction) {
                            CommandButton(model: model, command: .select, symbol: model.isSelecting ? "xmark" : nil)
                        }
                    #endif
                }
            }
            #if os(macOS)
                // In the place itself: what is over the stack of places, or beside it, is not on the screen while another
                // place than the first one is shown.
                .overlay {
                    if isTop, model.viewer != nil {
                        // It goes at once, since the photo can be one that is hidden now.
                        ViewerScreen(model: model, behind: behind)
                        // Nothing of the grid is seen through the bar of the window (VIEWER-31.1). On the way into full
                        // screen and out of it that bar has a height, too, where the photo is alone on black.
                        .background(
                            model.viewer?.isAlone == true ? AnyShapeStyle(.black) : AnyShapeStyle(.windowBackground),
                            ignoresSafeAreaEdges: .top
                        )
                        .transition(
                            .asymmetric(
                                insertion: .opacity.animation(.easeOut(duration: 0.15)), removal: .identity))
                    }
                }
                .inspector(
                    isPresented: Binding {
                        isTop && model.viewer?.details != nil
                    } set: {
                        if isTop, $0 != (model.viewer?.details != nil) { model.perform(.details) }
                    }
                ) {
                    DetailsList(model: model, rows: model.viewer?.details ?? [])
                    .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
                }
            #endif
    }

    /// Only for the place that is shown: on a Mac one below it is measured again without the sidebar once it is covered. Of
    /// a narrow window `MainView` tells it, also while no place is there.
    private func fit() {
        if isTop, tab == nil { model.fit(width: width, isCompact: false) }
    }

    /// Whether the bar above is about the open photo. An iPhone and an iPad have one of its own over it.
    private var isPhotoInBar: Bool {
        #if os(macOS)
            model.viewer != nil
        #else
            false
        #endif
    }

    @ViewBuilder private var content: some View {
        switch model.main {
        case .noLibrary, .reading, .unavailable: NothingToShow(model: model, picker: picker)
        case .photos, .allTags:
            if let tagPlace {
                #if os(macOS)
                    TagColumns(model: model, picker: picker, open: tagPlace, renamedLine: $renamedLine)
                #else
                    TagLevel(model: model, picker: picker, place: tagPlace, index: index)
                #endif
            } else {
                PhotoGrid(
                    model: model, index: isCurrent ? index : nil, bars: bars, behind: behind,
                    sectionAtTop: sectionAtTop,
                    beginsAtEdge: beginsAtEdge, hasName: hasName,
                    inset: max(camera.leading, camera.trailing)
                )
                .scrollEdgeEffectHidden(hasOwnBand, for: .top)
                .overlay(alignment: .top) {
                    if tab != nil {
                        #if os(iOS)
                            HeadShade(height: bars.top, isOverPhotos: isOverPhotos)
                        #endif
                    } else if hasOwnBand {
                        // The thinnest one: a thicker one hides more than the band that a Mac's system has without the row.
                        Rectangle().fill(.ultraThinMaterial.materialActiveAppearance(.active)).frame(height: bars.top)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .ignoresSafeArea(edges: camera.edges)
                .onGeometryChange(for: EdgeInsets.self) {
                    $0.safeAreaInsets
                } action: {
                    bars = $0
                }
                .overlay {
                    if let grid, grid.inside.isEmpty, let text = grid.emptyText { nothing(text) }
                }
                #if os(iOS)
                    .overlay {
                        if tab == .search, isTop, !model.searchExamples.isEmpty { SearchExamples(model: model) }
                    }
                #endif
                .safeAreaBar(edge: .top, spacing: 0) {
                    if let bar = model.filterBar, isCurrent {
                        FilterRow(model: model, bar: bar, isTop: isTop)
                            .environment(\.colorScheme, isOverPhotos ? .dark : scheme)
                    }
                }
                #if os(macOS)
                    .toolbarBackgroundVisibility(
                        hasOwnBand && model.viewer == nil ? .hidden : .automatic, for: .windowToolbar)
                #else
                    // The system goes by the photos and not by the band: over dark ones it makes the title white.
                    .toolbarColorScheme(
                        model.viewer != nil ? nil : isOverPhotos ? .dark : scheme, for: .navigationBar)
                #endif
                // An open photo lies over the grid and over the row.
                .accessibilityHidden(model.viewer != nil)
                .searchField(model, cursor, isTop: isTop, isThere: tab == nil || tab == .search && index == 0)
            }
        }
    }

    /// - Parameter text: `Grid.emptyText`, where the first of several lines says what is there.
    private func nothing(_ text: String) -> some View {
        let lines = text.split(separator: "\n", maxSplits: 1)
        return ContentUnavailableView {
            Label {
                if lines.count > 1 { Text(verbatim: String(lines[0])) } else { Text("沒有照片") }
            } icon: {
                Image(systemName: lines.count > 1 ? "magnifyingglass" : "photo")
            }
        } description: {
            Text(verbatim: String(lines.last ?? ""))
        }
        .allowsHitTesting(false)
    }
}

/// What stands under the title: the date of the photos at the top and where the place is, or on a Mac how many photos are
/// selected. An iPhone and an iPad say that below the grid.
private struct Subtitle: ViewModifier {
    let model: AppModel
    let grid: Grid?
    let isTop: Bool
    let sectionAtTop: SectionAtTop

    func body(content: Content) -> some View { content.navigationSubtitle(Text(verbatim: text)) }

    private var text: String {
        #if os(macOS)
            // The open photo has the bar of the window.
            if model.viewer != nil { return "" }
            if isTop, let selected = model.selectionText { return selected }
        #endif
        return sectionAtTop.subtitle(of: grid)
    }
}

extension SectionAtTop {
    fileprivate func subtitle(of grid: Grid?) -> String { grid?.subtitle(at: firstPhoto, isScrolled: isScrolled) ?? "" }
}

#if os(iOS)
    /// The title of a tab, and what stands under it, as in Apple Photos. The system would make its own small, and put it in
    /// the middle, as soon as a person scrolls.
    private struct LargeTitle: View {
        let name: String
        let grid: Grid?
        let sectionAtTop: SectionAtTop
        let isOverPhotos: Bool

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).font(.largeTitle.bold())
                Text(verbatim: sectionAtTop.subtitle(of: grid)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            .lineLimit(1)
            // As far down as in Apple Photos.
            .offset(y: 4)
            .foregroundStyle(isOverPhotos ? .white : .primary)
            // The bar does not grow with the text.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
#endif

/// What the photos cover beside the safe area, so that they reach both edges of an iPhone (BROWSE-39.1).
private struct CameraRoom: Equatable {
    /// Of the grid.
    var width = 0.0
    var leading = 0.0
    var trailing = 0.0

    init() {}

    init(_ place: GeometryProxy, isPhone: Bool) {
        if isPhone {
            // The sidebar of a large phone takes more than that, and the photos stay beside it.
            let camera = [place.safeAreaInsets.leading, place.safeAreaInsets.trailing].map { $0 < 100 ? $0 : 0 }
            (leading, trailing) = (camera[0], camera[1])
        }
        width = place.size.width + leading + trailing
    }

    var edges: Edge.Set {
        var edges = Edge.Set.vertical
        if leading > 0 { edges.insert(.leading) }
        if trailing > 0 { edges.insert(.trailing) }
        return edges
    }
}

#if os(iOS)
    /// What is below the grid while the selecting goes on.
    private struct SelectingBar: View {
        let model: AppModel

        var body: some View {
            BarBelow(model: model) {
                Text(verbatim: model.selectionText ?? "")
                    .font(.headline)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .frame(minHeight: BarIcon.sizeBelow)
                    .glassEffect(in: .rect(cornerRadius: BarIcon.sizeBelow / 2))
            }
            .padding(.vertical, 8)
        }
    }

    /// `更多` above the grid while the selecting goes on (SELECTION-17.1).
    private struct SelectionMenu: View {
        let model: AppModel

        var body: some View {
            Menu {
                Lines(model: model)
            } label: {
                Label("更多", systemImage: "ellipsis")
            }
            .help("選取的照片還可以做的事")
            .disabled(model.selected == nil)
        }

        /// By itself, so that nobody asks for the files of all that are selected while a finger goes over the grid.
        private struct Lines: View {
            let model: AppModel

            var body: some View {
                ForEach(model.selectionMenu, id: \.action) { item in
                    Button(item.title, systemImage: item.action.symbol) {
                        if let photo = model.selected { model.choose(item.action, on: photo) }
                    }
                }
            }
        }
    }
#endif

/// What takes long, and what went wrong.
struct Messages: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            if let activity = model.activity {
                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(verbatim: activity.text).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                    if activity.offersToStop {
                        Button("停止") { model.stopDownloading() }
                            .help("不再下載，這些照片也不會拷貝或分享")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect()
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
        #if os(macOS)
            if !notice.files.isEmpty {
                Button("在 Finder 中顯示") {
                    NSWorkspace.shared.activateFileViewerSelecting(notice.files)
                    model.endNoticeOfFiles()
                }
                .help("打開這些檔案所在的資料夾，之後不再提醒")
            }
        #endif
    }

    private func words(of notice: Notice) -> some View {
        Label {
            Text(verbatim: notice.text)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}
