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
        @Environment(\.horizontalSizeClass) private var width
        @Environment(\.verticalSizeClass) private var tallness

        /// Whether the details have no room beside the photo.
        private var areBelow: Bool { width == .compact && tallness == .regular }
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
                DetailsList(model: model, rows: model.viewer?.details ?? [])
                    .presentationDetents([.medium, .large])
                    // The photo above it can still be moved.
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
            .statusBarHidden(model.viewer?.isAlone == true)
            .persistentSystemOverlays(model.viewer?.isAlone == true ? .hidden : .automatic)
            .allowsHitTesting(model.viewer != nil)
            .accessibilityHidden(model.viewer == nil)
            .accessibilityAction(.escape) { model.perform(.back) }
        #else
            // The pointer is the grid's again as soon as the photo begins to go back.
            photo.allowsHitTesting(model.viewer != nil)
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
                if !viewer.isAlone { surroundings(viewer).zIndex(1).transition(Self.fading) }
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
                ViewerBar(model: model, photo: viewer.photo)
                Spacer()
            #else
                HStack {
                    side(.previous, "chevron.left", to: viewer.previous)
                    Spacer()
                    side(.next, "chevron.right", to: viewer.next)
                }
                .frame(maxHeight: .infinity)
            #endif
            Messages(model: model)
            if sheet == 0 {
                if let playback = state.playback, !playback.zoomsItself {
                    VideoControls(model: model, viewer: viewer, playback: playback).padding(.horizontal, 16)
                }
                if viewer.showsRow { PhotoRow(model: model) }
            }
        }
        .padding(.bottom, max(6, sheet))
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
    /// What is above the photo.
    private struct ViewerBar: View {
        let model: AppModel
        let photo: PhotoPath
        @Environment(\.verticalSizeClass) private var tallness

        var body: some View {
            // An iPhone held sideways has no room above it that the system keeps free, and much at its sides.
            let isSideways = tallness == .compact
            HStack(spacing: 8) {
                CommandButton(model: model, command: .back, symbol: "chevron.backward").onGlass()
                Text(verbatim: model.drawing(of: photo)?.name ?? "")
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 14)
                    .frame(height: BarIcon.size)
                    .glassEffect()
                    .frame(maxWidth: .infinity)
                ViewerButtons(model: model, photo: photo)
            }
            // As the system's bars do: a button that is pressed long shows its name large.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            // Where the grid has its own.
            .padding(.leading, isSideways ? -24 : 16)
            .padding(.trailing, isSideways && model.viewer?.details == nil ? -24 : 16)
            .padding(.top, isSideways ? 24 : 0)
            // Beside the buttons that the window of an iPad has there (VIEWER-26.1).
            .containerCornerOffset(.leading, sizeToFit: true)
        }
    }

    private struct BarIcon: ButtonStyle {
        static let size = 44.0

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .labelStyle(.iconOnly)
                .font(.body.weight(.medium))
                .frame(width: Self.size, height: Self.size)
                .contentShape(.circle)
        }
    }
#endif

extension View {
    /// A button above the photo, or below the grid. On a Mac the bar of the window draws it.
    func onGlass(isOn: Bool = false) -> some View {
        #if os(iOS)
            menuStyle(.button)
                .buttonStyle(BarIcon())
                .glassEffect(.regular.tint(isOn ? .accentColor : nil).interactive(), in: .circle)
                .foregroundStyle(isOn ? .white : .primary)
                .accessibilityShowsLargeContentViewer()
        #else
            self
        #endif
    }
}

/// Sharing, the heart, the details, and a menu with the rest. On a Mac they are in the bar of the window.
struct ViewerButtons: View {
    let model: AppModel
    let photo: PhotoPath
    @State private var anchor = Anchor()

    var body: some View {
        let items = model.menu(on: photo)
        ShareButton(model: model)
        heart
        CommandButton(model: model, command: .details, symbol: "info.circle")
            .toggleStyle(.button)
            .onGlass(isOn: model.viewer?.details != nil)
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

    /// It tells by its form whether the photo has one, and is never drawn as pressed (EDITING-20.1). Unlike the key of the
    /// command, it is of use too while the cursor is in a field of the details.
    private var heart: some View {
        let state = model.state(of: .favorite)
        let isOn = state.isOn == true
        return Button(state.title, systemImage: isOn ? "heart.fill" : "heart") {
            model.choose(isOn ? .unfavorite : .favorite, on: photo)
        }
        .help(Text(verbatim: state.help))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .onGlass()
    }
}

/// Shares the open photo, or those that are selected. The system's own button would have the files before the model hands
/// them over.
struct ShareButton: View {
    let model: AppModel
    @State private var anchor = Anchor()

    var body: some View {
        CommandButton(model: model, command: .share, symbol: FileMenuItem.Action.share.symbol) {
            model.share(from: anchor.view)
        }
        .onGlass()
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
        .padding(.vertical, 90)
    }
}
