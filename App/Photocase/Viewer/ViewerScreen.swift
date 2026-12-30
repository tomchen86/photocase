import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The open photo with what is around it. On an iPhone and an iPad it lies over the whole window, also while no photo is
/// open, since a photo grows out of the grid; on a Mac it is beside the sidebar, and nothing is there without a photo.
struct ViewerScreen: View {
    let model: AppModel
    let behind: GridBehind
    @State private var state = StageState()
    /// The one that was open last.
    @State private var last: PhotoPath?
    #if os(iOS)
        @State private var height = 0.0
        /// How high the details below the photo are, and how high they were before the person was in a field.
        @State private var detent = PresentationDetent.medium
        @State private var detentBefore = PresentationDetent.medium
        @Environment(\.horizontalSizeClass) private var width
        @Environment(\.verticalSizeClass) private var tallness

        /// Whether the details have no room beside the photo.
        private var areBelow: Bool { width == .compact && tallness == .regular }
    #else
        @Environment(\.colorScheme) private var colorScheme
    #endif

    var body: some View {
        #if os(iOS)
            HStack(spacing: 0) {
                photo
                    // The keyboard of a field in the details is not for the photo.
                    .ignoresSafeArea(.keyboard)
                    .onGeometryChange(for: Double.self) {
                        $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom
                    } action: {
                        height = $0
                    }
                if !areBelow, let rows = model.viewer?.details {
                    DetailsList(model: model, rows: rows)
                        .frame(width: 340)
                        .background { Rectangle().fill(.background.secondary).ignoresSafeArea() }
                }
            }
            .sheet(
                isPresented: Binding {
                    areBelow && model.viewer?.details != nil
                } set: {
                    if !$0, model.viewer?.details != nil { model.perform(.details) }
                }
            ) {
                DetailsList(model: model, rows: model.viewer?.details ?? [], sheet: detent)
                    .presentationDetents([.medium, .large], selection: $detent)
                    // The photo above it can still be moved.
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
            .onChange(of: model.viewer?.details == nil) { (detent, detentBefore) = (.medium, .medium) }
            // The keyboard covers the lower half.
            .onChange(of: model.viewer?.typing != nil) { _, isTyping in
                if isTyping { detentBefore = detent }
                detent = isTyping ? .large : detentBefore
            }
            .statusBarHidden(model.viewer?.isAlone == true)
            .persistentSystemOverlays(model.viewer?.isAlone == true ? .hidden : .automatic)
            .allowsHitTesting(model.viewer != nil)
            .accessibilityHidden(model.viewer == nil)
            .accessibilityAction(.escape) { model.perform(.back) }
        #else
            // The pointer is the grid's again as soon as the photo begins to go back.
            photo
                .ignoresSafeArea(.container, edges: isAlone ? .top : [])
                .allowsHitTesting(model.viewer != nil)
        #endif
    }

    private var photo: some View {
        ZStack {
            #if os(iOS)
                StageArea(model: model, state: state, behind: behind, room: areBelow ? height / 4 : 0)
                    .ignoresSafeArea()
            #else
                if model.viewer != nil || state.isThere {
                    StageArea(model: model, state: state, behind: behind).transition(.identity)
                }
            #endif
            if let viewer = model.viewer, !state.isLeaving {
                // Without a layer of its own, what fades away does so below the stage.
                if let drawing = model.drawing(of: viewer.photo) {
                    FileMessage(model: model, photo: viewer.photo, kind: drawing.kind).zIndex(1)
                }
                #if os(macOS)
                    surroundings(viewer).zIndex(1).transition(Self.fading)
                #else
                    if !viewer.isAlone { surroundings(viewer).zIndex(1).transition(Self.fading) }
                #endif
            }
        }
        // The first one decides, where closing the viewer changes the others too.
        .animation(isLastHidden || !isGoing ? nil : .easeOut(duration: 0.2), value: isGoing)
        .animation(isAlone ? .easeOut(duration: 0.2) : nil, value: isAlone)
        .animation(.easeOut(duration: 0.2), value: state.playback == nil)
        .onChange(of: model.viewer?.photo) { last = $1 ?? last }
    }

    private var isAlone: Bool { model.viewer?.isAlone == true }
    private var isGoing: Bool { model.viewer == nil || state.isLeaving }

    /// Coming, only the fading is animated: on an iPad the way of the buttons from no size to theirs would be too.
    private static let fading = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.2)), removal: .opacity)

    /// Then its name and the small pictures beside it go at once, and do not fade.
    private var isLastHidden: Bool { last.map { model.drawing(of: $0) == nil } ?? false }

    private func surroundings(_ viewer: Viewer) -> some View {
        VStack(spacing: 10) {
            #if os(iOS)
                ViewerBar(model: model, viewer: viewer)
                    // Of a high sheet with the details, only their upper edges would stand out.
                    .opacity(sheet > 0 && detent == .large ? 0 : 1)
            #endif
            Spacer(minLength: 0)
            if !viewer.isAlone { Messages(model: model) }
            if sheet == 0 {
                controls(viewer)
                if !viewer.isAlone, viewer.showsRow { PhotoRow(model: model) }
                #if os(iOS)
                    ViewerTools(model: model).padding(.top, 6)
                #endif
            }
        }
        #if os(iOS)
            .padding(.bottom, sheet == 0 ? BarIcon.edge : sheet + 34)
            .ignoresSafeArea(.container, edges: .bottom)
        #else
            .frame(maxWidth: .infinity)
            .padding(.bottom, viewer.isAlone ? 28 : 6)
            // Not above what is below the photo: they would go from under the pointer each time a video follows a photo.
            .background {
                HStack {
                    if !viewer.isAlone || viewer.arrow == .left {
                        side(.previous, "chevron.left", to: viewer.previous)
                    }
                    Spacer()
                    if !viewer.isAlone || viewer.arrow == .right {
                        side(.next, "chevron.right", to: viewer.next)
                    }
                }
            }
            .environment(\.colorScheme, viewer.isAlone ? .dark : colorScheme)
        #endif
    }

    /// They keep their room while they are hidden, so that nothing around them moves.
    @ViewBuilder private func controls(_ viewer: Viewer) -> some View {
        if let playback = state.playback {
            VideoControls(model: model, viewer: viewer, playback: playback)
                .padding(.horizontal, 16)
                .opacity(viewer.showsControls ? 1 : 0)
                .allowsHitTesting(viewer.showsControls)
                .accessibilityHidden(!viewer.showsControls)
                .animation(.easeOut(duration: 0.2), value: viewer.showsControls)
        }
    }

    /// How much of the photo the details cover on an iPhone.
    private var sheet: Double {
        #if os(iOS)
            areBelow && model.viewer?.details != nil ? height / 2 : 0
        #else
            0
        #endif
    }

    #if os(macOS)
        /// It goes on as a swipe does, also while the key of the command belongs to a field (EDITING-8.1).
        private func side(_ command: Command, _ symbol: String, to photo: PhotoPath?) -> some View {
            let state = model.state(of: command)
            return Button {
                if let photo { model.jump(to: photo) }
            } label: {
                Label {
                    Text(verbatim: state.title)
                } icon: {
                    Image(systemName: symbol)
                }
            }
            .buttonStyle(SideButton())
            .help(Text(verbatim: state.help))
            .opacity(photo == nil ? 0 : 1)
            .disabled(photo == nil)
        }

        private struct SideButton: ButtonStyle {
            func makeBody(configuration: Configuration) -> some View {
                configuration.label
                    .labelStyle(.iconOnly)
                    .font(.title2.weight(.semibold))
                    .frame(width: 40, height: 72)
                    .contentShape(.rect)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
                    .padding(8)
            }
        }
    #endif
}

#if os(iOS)
    /// What is above the photo (VIEWER-35.1).
    private struct ViewerBar: View {
        let model: AppModel
        let viewer: Viewer
        /// How far the middle of the photo is from the trailing edge of the room for the bar.
        @State private var middle: Double?
        @Environment(\.verticalSizeClass) private var tallness

        var body: some View {
            // An iPhone held sideways has no room above it that the system keeps free, and much at its sides.
            let isSideways = tallness == .compact
            let trailing = isSideways && viewer.details == nil ? -24.0 : 16
            InTheMiddle(middle: middle.map { $0 - trailing }) {
                CommandButton(model: model, command: .back, symbol: "chevron.backward").onGlass()
                day
                ViewerButtons(model: model, photo: viewer.photo)
            }
            // As the system's bars do: a button that is pressed long shows its name large.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            // Where the grid has its own.
            .padding(.leading, isSideways ? -24 : 16)
            .padding(.trailing, trailing)
            .padding(.top, isSideways ? 24 : 0)
            // Beside the buttons that the window of an iPad has there (VIEWER-26.1).
            .containerCornerOffset(.leading, sizeToFit: true)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Double.self) {
                ($0.size.width + $0.safeAreaInsets.leading - $0.safeAreaInsets.trailing) / 2
            } action: {
                middle = $0
            }
        }

        private var day: some View {
            let lines = [viewer.day?.day, viewer.day?.time].compactMap(\.self)
            return Button {
                model.perform(.details)
            } label: {
                VStack(spacing: 0) {
                    ForEach(lines.indices, id: \.self) { line in
                        Text(verbatim: lines[line]).font(line == 0 ? .headline : .caption)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 14)
                .frame(minWidth: 122, minHeight: BarIcon.size)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .help(Text(verbatim: model.state(of: .details).help))
            .accessibilityShowsLargeContentViewer { Text(verbatim: lines.joined(separator: "\n")) }
        }
    }

    /// Has the second of three views in the middle of the screen, or as near to it as the two at the ends let it.
    private struct InTheMiddle: Layout {
        /// How far that is from the trailing end. Nil until it is known.
        let middle: Double?

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            return CGSize(
                width: proposal.width ?? sizes.map(\.width).reduce(0, +), height: sizes.map(\.height).max() ?? 0)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard subviews.count == 3 else { return }
            let ends = [subviews[0], subviews[2]].map { $0.sizeThatFits(.unspecified).width + 8 }
            let room = ProposedViewSize(width: max(0, bounds.width - ends[0] - ends[1]), height: nil)
            let half = subviews[1].sizeThatFits(room).width / 2
            let wanted = bounds.maxX - (middle ?? bounds.width / 2)
            let x = max(min(wanted, bounds.maxX - ends[1] - half), bounds.minX + ends[0] + half)
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .center, proposal: room)
            subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        }
    }

    /// What is below the photo, and over its details on an iPhone held upright.
    struct ViewerTools: View {
        let model: AppModel

        var body: some View {
            let hasDetails = model.viewer?.details != nil
            BarBelow(model: model) {
                HStack(spacing: 0) {
                    // Each shows its own name large.
                    Group {
                        if let photo = model.viewer?.photo { HeartButton(model: model, photo: photo) }
                        CommandButton(
                            model: model, command: .details, symbol: hasDetails ? "info.circle.fill" : "info.circle"
                        )
                        .toggleStyle(.button)
                        CommandButton(model: model, command: .tags, symbol: "tag")
                    }
                    .accessibilityShowsLargeContentViewer()
                }
                .buttonStyle(BarIcon(width: 54, height: BarIcon.sizeBelow))
                .glassEffect(.regular.interactive(), in: .capsule)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
    }

    /// The bar at the bottom of the screen, where Apple Photos has it: sharing at the left, and `content` in the middle.
    struct BarBelow<Content: View>: View {
        let model: AppModel
        @ViewBuilder let content: Content

        var body: some View {
            HStack(spacing: 12) {
                ShareButton(model: model, size: BarIcon.sizeBelow).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                content.frame(maxWidth: .infinity)
                // So that the middle is that of the screen.
                Color.clear.frame(width: BarIcon.sizeBelow, height: BarIcon.sizeBelow)
            }
            .padding(.horizontal, BarIcon.edge)
        }
    }

    struct BarIcon: ButtonStyle {
        static let size = 44.0
        static let sizeBelow = 48.0
        /// How far the bar below is from the edges of the screen.
        static let edge = 28.0

        var width = size
        var height = size
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .labelStyle(.iconOnly)
                .font(.body.weight(.medium))
                // The system leaves that to a style of one's own.
                .foregroundStyle(isEnabled ? .primary : .tertiary)
                .frame(width: width, height: height)
                .contentShape(.rect)
        }
    }
#endif

extension View {
    /// A button above the photo, or in the bar below. On a Mac the bar of the window draws it.
    func onGlass(size: Double = 44) -> some View {
        #if os(iOS)
            menuStyle(.button)
                .buttonStyle(BarIcon(width: size, height: size))
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityShowsLargeContentViewer()
        #else
            self
        #endif
    }
}

/// Sharing, the heart, the details, and a menu with the rest, in the bar of a Mac's window. An iPhone and an iPad have only the
/// menu above the photo.
struct ViewerButtons: View {
    let model: AppModel
    let photo: PhotoPath
    @State private var anchor = Anchor()

    var body: some View {
        let items = model.menu(on: photo)
        #if os(macOS)
            ShareButton(model: model)
            HeartButton(model: model, photo: photo)
            CommandButton(model: model, command: .details, symbol: "info.circle").toggleStyle(.button)
        #endif
        Menu {
            Section {
                ForEach(items.filter { ![.share, .favorite, .unfavorite].contains($0.action) }, id: \.action) { item in
                    Button(item.title, systemImage: item.action.symbol) {
                        if let view = anchor.view { model.perform(item, on: photo, from: view) }
                    }
                }
            }
            Section {
                #if os(iOS)
                    CommandButton(model: model, command: .previous, symbol: "chevron.left")
                    CommandButton(model: model, command: .next, symbol: "chevron.right")
                #endif
                CommandButton(model: model, command: .larger, symbol: "plus.magnifyingglass")
                CommandButton(model: model, command: .smaller, symbol: "minus.magnifyingglass")
                CommandButton(model: model, command: .actualSize, symbol: "1.magnifyingglass")
                CommandButton(model: model, command: .playPause, symbol: "playpause")
                CommandButton(model: model, command: .skipBack, symbol: "gobackward")
                CommandButton(model: model, command: .skipForward, symbol: "goforward")
                CommandButton(model: model, command: .loop, symbol: "repeat")
                #if os(macOS)
                    CommandButton(model: model, command: .row, symbol: "rectangle.bottomthird.inset.filled")
                #endif
            }
        } label: {
            Label("更多", systemImage: "ellipsis")
        }
        .help("這張照片還可以做的事")
        .onGlass()
        .background { AnchorView(anchor: anchor) }
    }
}

/// It tells by its form whether the photo has one, and is never drawn as pressed (EDITING-20.1). Unlike the key of the command,
/// it is of use too while the cursor is in a field of the details.
struct HeartButton: View {
    let model: AppModel
    let photo: PhotoPath

    var body: some View {
        let state = model.state(of: .favorite)
        let isOn = state.isOn == true
        Button(state.title, systemImage: isOn ? "heart.fill" : "heart") {
            model.choose(isOn ? .unfavorite : .favorite, on: photo)
        }
        .help(Text(verbatim: state.help))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .disabled(!model.canChangePhotos)
    }
}

/// Shares the open photo, or those that are selected. The system's own button would have the files before the model hands
/// them over.
struct ShareButton: View {
    let model: AppModel
    var size = 44.0
    @State private var anchor = Anchor()

    var body: some View {
        CommandButton(model: model, command: .share, symbol: FileMenuItem.Action.share.symbol) {
            model.share(from: anchor.view)
        }
        .onGlass(size: size)
        .background { AnchorView(anchor: anchor) }
    }
}

/// A place in the window at which the system's windows point.
@MainActor private final class Anchor { weak var view: PlatformView? }

#if os(iOS)
    private struct AnchorView: UIViewRepresentable {
        let anchor: Anchor
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            anchor.view = view
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {}
    }
#else
    private struct AnchorView: NSViewRepresentable {
        let anchor: Anchor
        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            anchor.view = view
            return view
        }
        func updateNSView(_ view: NSView, context: Context) {}
    }
#endif

/// Why the file is not there yet, or cannot be shown, over its thumbnail.
private struct FileMessage: View {
    let model: AppModel
    let photo: PhotoPath
    let kind: PhotoDrawing.Kind
    @State private var anchor = Anchor()
    @Environment(\.colorScheme) private var colorScheme

    /// What is above the photo, and below it.
    #if os(iOS)
        private static let roomForBars = 106.0
    #else
        private static let roomForBars = 90.0
    #endif

    var body: some View {
        switch kind {
        case .downloading(let text):
            card {
                ProgressView().allowsHitTesting(false)
                Text(verbatim: text).monospacedDigit().allowsHitTesting(false)
            }
        case .problem(let problem):
            card {
                Text(verbatim: problem.text).allowsHitTesting(false)
                switch problem.help {
                case .openElsewhere:
                    Button("用其他 App 打開") {
                        FileActions.anchor = anchor.view
                        model.choose(.openElsewhere, on: photo)
                    }
                    .help("選一個能打開這個檔案的 App")
                    .background { AnchorView(anchor: anchor) }
                case .tryAgain:
                    Button("再試一次") { model.downloadAgain() }
                        .help("再下載這個檔案一次")
                case .refresh: CommandButton(model: model, command: .refresh)
                }
            }
        case .waiting, .picture, .animation, .video, .webVideo: EmptyView()
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        let content = VStack(spacing: 14, content: content)
            .multilineTextAlignment(.center)
            .buttonStyle(.borderedProminent)
            .padding(20)
        // It scrolls where the text is larger than the screen.
        return ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: 420)
        // Only the button is for the fingers. A swipe that begins on the rest goes on to the next photo.
        .background { Color.clear.glassEffect(in: .rect(cornerRadius: 22)).allowsHitTesting(false) }
        // The photo is alone on black, and the text is not in the glass, which would see to that.
        .environment(\.colorScheme, model.viewer?.isAlone == true ? .dark : colorScheme)
        .padding(.horizontal, 24)
        .padding(.vertical, Self.roomForBars)
    }
}
