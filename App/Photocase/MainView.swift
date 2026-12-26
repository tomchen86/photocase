import PhotocaseAppModel
import SwiftUI

/// The one window: the sidebar, and beside it the place that is shown, above those that a person can go back to.
struct MainView: View {
    let model: AppModel
    @Bindable var picker: FolderPicker
    /// What an iPhone shows, where only one of the two has room: the photos first.
    @State private var column = NavigationSplitViewColumn.detail
    @State private var columns = NavigationSplitViewVisibility.automatic
    @State private var behind = GridBehind()
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    #if os(macOS)
        @State private var wasAway = false
        /// What was there before the photo was alone in full screen.
        @State private var columnsBefore: NavigationSplitViewVisibility?
    #endif

    /// A place that was opened from another one.
    private struct Step: Hashable {
        var index: Int
        var place: Place
    }

    private var places: some View {
        NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $column) {
            Sidebar(model: model, picker: picker, column: $column)
        } detail: {
            NavigationStack(path: steps) {
                PlaceView(model: model, picker: picker, behind: behind, index: 0)
                    .navigationDestination(for: Step.self) { step in
                        PlaceView(model: model, picker: picker, behind: behind, index: step.index)
                    }
            }
            #if os(macOS)
                .overlay {
                    if model.viewer != nil {
                        // It goes at once, since the photo can be one that is hidden now.
                        ViewerScreen(model: model, behind: behind).transition(
                            .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.15)), removal: .identity))
                    }
                }
                .inspector(
                    isPresented: Binding {
                        model.viewer?.details != nil
                    } set: {
                        if $0 != (model.viewer?.details != nil) { model.perform(.details) }
                    }
                ) {
                    DetailsList(model: model, rows: model.viewer?.details ?? [])
                    .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
                }
            #endif
        }
    }

    var body: some View {
        content
            .fileImporter(isPresented: $picker.isOpen, allowedContentTypes: [.folder]) { result in
                guard case .success(let folder) = result else { return }
                switch picker.purpose {
                case .add: model.choose(folder)
                case .locate(let library): model.locate(library, at: folder)
                }
            }
            .asks(model, isOnTop: model.viewer?.details == nil)
            .sheet(
                isPresented: Binding {
                    model.settings != nil
                } set: {
                    if !$0 { model.closeSettings() }
                }
            ) {
                SettingsSheet(model: model)
            }
            .task { model.start() }
            .onChange(of: reducesMotion, initial: true) { model.reducesMotion = reducesMotion }
            .task {
                let changes = NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange)
                model.savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                for await _ in changes.map({ _ in }) {
                    model.savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                }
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
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in
                    model.setFullScreen(true)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
                    model.setFullScreen(false)
                }
                .toolbarVisibility(model.viewer?.isAlone == true ? .hidden : .automatic, for: .windowToolbar)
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
        #endif
    }

    private var steps: Binding<[Step]> {
        Binding {
            model.places.enumerated().dropFirst().map { Step(index: $0.offset, place: $0.element) }
        } set: { steps in
            for _ in steps.count..<max(steps.count, model.places.count - 1) { model.perform(.back) }
        }
    }
}

extension View {
    /// Asks what the model asks. The system shows it only from what lies on top of the window: the tree of tags, or else the
    /// details, or else all of it.
    func asks(_ model: AppModel, isOnTop: Bool = true) -> some View {
        alert(
            Text(verbatim: model.question?.title ?? ""),
            // Only its buttons answer: the system may close it before it does what the button says.
            isPresented: Binding {
                isOnTop && model.question != nil
            } set: { _ in
            },
            presenting: model.question
        ) { question in
            Button(role: .cancel) { model.answer(agree: false) }
            Button {
                model.answer(agree: true)
            } label: {
                Text(verbatim: question.agree)
            }
        } message: { question in
            Text(verbatim: question.text)
        }
    }
}
