import PhotocaseAppModel
import SwiftUI

/// The one window: the sidebar, and beside it the place that is shown, above those that a person can go back to.
struct MainView: View {
    let model: AppModel
    @Bindable var picker: FolderPicker
    /// What an iPhone shows, where only one of the two has room: the photos first.
    @State private var column = NavigationSplitViewColumn.detail
    @State private var wasAway = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    #if os(iOS)
        @Environment(\.scenePhase) private var phase
    #endif

    /// A place that was opened from another one.
    private struct Step: Hashable {
        var index: Int
        var place: Place
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $column) {
            Sidebar(model: model, picker: picker, column: $column)
        } detail: {
            NavigationStack(path: steps) {
                PlaceView(model: model, picker: picker, index: 0)
                    .navigationDestination(for: Step.self) { step in
                        PlaceView(model: model, picker: picker, index: step.index)
                    }
            }
        }
        .fileImporter(isPresented: $picker.isOpen, allowedContentTypes: [.folder]) { result in
            guard case .success(let folder) = result else { return }
            switch picker.purpose {
            case .add: model.choose(folder)
            case .locate(let library): model.locate(library, at: folder)
            }
        }
        .alert(
            Text(verbatim: model.question?.title ?? ""),
            // Only its buttons answer: the system may close it before it does what the button says.
            isPresented: Binding {
                model.question != nil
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
        #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                wasAway = true
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                comeBack()
            }
        #else
            .onChange(of: phase) {
                // Between the two it is inactive, as under the system's alerts, which is not away.
                if phase == .background { wasAway = true }
                if phase == .active { comeBack() }
            }
        #endif
    }

    private func comeBack() {
        guard wasAway else { return }
        wasAway = false
        model.comeToFront()
    }

    private var steps: Binding<[Step]> {
        Binding {
            model.places.enumerated().dropFirst().map { Step(index: $0.offset, place: $0.element) }
        } set: { steps in
            for _ in steps.count..<max(steps.count, model.places.count - 1) { model.perform(.back) }
        }
    }
}
