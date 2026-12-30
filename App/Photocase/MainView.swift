import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The one window: the sidebar, and beside it the place that is shown, above those that a person can go back to.
struct MainView: View {
    let model: AppModel
    @Bindable var picker: FolderPicker
    @State private var columns = NavigationSplitViewVisibility.automatic
    @State private var behind = GridBehind()
    @State private var cursor = SearchCursor()
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var sizeClass
        /// Of the window.
        @State private var width = 0.0
    #endif
    #if os(macOS)
        @State private var wasAway = false
        /// What was there before the photo was alone in full screen.
        @State private var columnsBefore: NavigationSplitViewVisibility?
        /// Of the window, before it went into full screen.
        @State private var frameBefore: CGRect?
    #endif

    /// The line of a Mac in which the name of a category or a tag is a field now. Without one, a sheet asks for it.
    @State private var renamedLine: TagPath?

    @ViewBuilder private var places: some View {
        #if os(iOS)
            if model.tab != nil {
                TabsView(model: model, picker: picker, behind: behind, cursor: cursor, renamedLine: $renamedLine)
            } else {
                besideTheSidebar
            }
        #else
            besideTheSidebar
        #endif
    }

    private var besideTheSidebar: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(model: model, picker: picker)
        } detail: {
            NavigationStack(path: Step.path(of: model)) {
                place(0).navigationDestination(for: Step.self) { place($0.index) }
            }
        }
    }

    private func place(_ index: Int) -> some View {
        PlaceView(
            model: model, picker: picker, behind: behind, cursor: cursor, index: index, renamedLine: $renamedLine)
    }

    var body: some View {
        content
            .fileImporter(isPresented: $picker.isOpen, allowedContentTypes: picker.types) { result in
                guard case .success(let file) = result else { return }
                switch picker.purpose {
                case .add: model.choose(file)
                case .locate(let library): model.locate(library, at: file)
                case .importTemplate: model.importTemplate(file)
                }
            }
            .asks(model, isOnTop: !hasTagSheet && model.viewer?.details == nil)
            .modifier(TemplateSheets(model: model))
            .sheet(
                isPresented: Binding {
                    model.settings != nil
                } set: {
                    if !$0 { model.closeSettings() }
                }
            ) {
                SettingsSheet(model: model)
            }
            .sheet(
                isPresented: Binding {
                    hasTagSheet
                } set: {
                    if !$0 { model.closeTagForm() }
                }
            ) {
                TagSheet(model: model)
            }
            .onChange(of: model.tagForm == nil) { if model.tagForm == nil { renamedLine = nil } }
            .task { model.start() }
            .task { await FileActions.follow(model) }
            .onChange(of: reducesMotion, initial: true) { model.reducesMotion = reducesMotion }
            .onAppear { model.savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                model.savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            #if os(macOS)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                    wasAway = true
                    model.saveTyped()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    guard wasAway else { return }
                    wasAway = false
                    model.comeToFront()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) {
                    frameBefore = ($0.object as? NSWindow)?.frame
                }
                // Leave the sidebar and the inspector alone while AppKit saves or restores the window's frame.
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
                    model.setFullScreen(true)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) {
                    model.setFullScreen(false)
                    // It came back lower each time (VIEWER-45.1). On another display it stays where AppKit has it.
                    if let window = $0.object as? NSWindow, let frameBefore, window.frame != frameBefore,
                        window.screen?.frame.intersects(frameBefore) == true
                    {
                        window.setFrame(frameBefore, display: true)
                    }
                }
                .windowToolbarFullScreenVisibility(model.viewer == nil ? .automatic : .onHover)
                .onChange(of: model.viewer?.isAlone == true) { _, isAlone in
                    if isAlone { columnsBefore = columns }
                    columns = isAlone ? .detailOnly : columnsBefore ?? columns
                }
            #endif
    }

    @ViewBuilder private var content: some View {
        #if os(macOS)
            places
        #else
            ZStack {
                places
                ViewerScreen(model: model, behind: behind)
            }
            .background { Cover(model: model) }
            .onGeometryChange(for: Double.self) {
                $0.size.width + $0.safeAreaInsets.leading + $0.safeAreaInsets.trailing
            } action: {
                width = $0
            }
            .onChange(of: width) { fit() }
            .onChange(of: sizeClass) { fit() }
        #endif
    }

    #if os(iOS)
        /// A wide window stays wide until it says otherwise, and there the photos have less than all of its width: the place
        /// that is shown tells how much.
        private func fit() {
            let isCompact = sizeClass == .compact
            if width > 0, isCompact || model.tab != nil { model.fit(width: width, isCompact: isCompact) }
        }
    #endif

    private var hasTagSheet: Bool {
        guard let form = model.tagForm else { return false }
        return renamedLine.map { form.kind != .rename($0) } ?? true
    }
}

/// A place that was opened from another one.
struct Step: Hashable {
    /// In `AppModel.places`.
    var index: Int
    var place: Place

    /// Those of a tab, or of a wide window, for its stack.
    @MainActor static func path(in tab: AppTab? = nil, of model: AppModel) -> Binding<[Step]> {
        Binding {
            shown(in: tab, of: model)
        } set: { steps in
            // The stack of another tab waits as it is.
            guard tab == model.tab else { return }
            let count = shown(in: tab, of: model).count
            // A line that leads to another place, as `NavigationLink` has it.
            if steps.count > count, let place = steps.last?.place { return model.enter(place) }
            for _ in steps.count..<max(steps.count, count) { model.perform(.back) }
        }
    }

    @MainActor private static func shown(in tab: AppTab?, of model: AppModel) -> [Step] {
        let places = tab.map(model.places) ?? model.places
        // The page of `選集` is no place, and the first one of all others is what the stack begins with.
        let steps = places.enumerated().dropFirst(tab == .collections ? 0 : 1)
            .map { Step(index: $0.offset, place: $0.element) }
        #if os(macOS)
            // Beside the categories, not over them.
            return steps.filter { !$0.place.isBesideCategories }
        #else
            return steps
        #endif
    }
}

extension View {
    /// Asks what the model asks, but for what `TemplateSheets` asks. The system shows it only from what lies on top of the
    /// window: a form for a tag, or else the tree of tags, or else the details, or else all of it.
    func asks(_ model: AppModel, isOnTop: Bool = true) -> some View {
        alert(
            Text(verbatim: model.question?.title ?? ""),
            // Only its buttons answer: the system may close it before it does what the button says.
            isPresented: Binding {
                isOnTop && model.question != nil && model.templateSheet == nil
            } set: { _ in
            },
            presenting: model.question
        ) { question in
            Button(role: .cancel) { model.answer(agree: false) }
            Button(role: question.destroys ? .destructive : nil) {
                model.answer(agree: true)
            } label: {
                Text(verbatim: question.agree)
            }
        } message: { question in
            Text(verbatim: question.text)
        }
    }
}
