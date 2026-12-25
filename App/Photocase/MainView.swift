import PhotocaseAppModel
import PhotocaseCore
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

    /// The line of a Mac in which the name of a category or a tag is a field now. Without one, a sheet asks for it.
    @State private var renamedLine: TagPath?

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $column) {
            Sidebar(model: model, picker: picker, column: $column)
        } detail: {
            NavigationStack(path: steps) {
                PlaceView(model: model, picker: picker, index: 0, renamedLine: $renamedLine)
                    .navigationDestination(for: Step.self) { step in
                        PlaceView(model: model, picker: picker, index: step.index, renamedLine: $renamedLine)
                    }
            }
        }
        .fileImporter(isPresented: $picker.isOpen, allowedContentTypes: picker.types) { result in
            guard case .success(let file) = result else { return }
            switch picker.purpose {
            case .add: model.choose(file)
            case .locate(let library): model.locate(library, at: file)
            case .importTemplate: model.importTemplate(file)
            }
        }
        // Over a sheet, only the sheet can ask.
        .modifier(Asking(model: model, canAsk: !hasTagSheet && model.templateSheet == nil))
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

    private var hasTagSheet: Bool {
        guard let form = model.tagForm else { return false }
        return renamedLine.map { form.kind != .rename($0) } ?? true
    }

    private var steps: Binding<[Step]> {
        Binding {
            shownSteps
        } set: { steps in
            // A line that leads to another place, as `NavigationLink` has it.
            if steps.count > shownSteps.count, let place = steps.last?.place { return model.enter(place) }
            for _ in steps.count..<max(steps.count, shownSteps.count) { model.perform(.back) }
        }
    }

    private var shownSteps: [Step] {
        let steps = model.places.enumerated().dropFirst().map { Step(index: $0.offset, place: $0.element) }
        #if os(macOS)
            // Beside the categories, not over them.
            return steps.filter { !$0.place.isBesideCategories }
        #else
            return steps
        #endif
    }
}

/// A place that was opened from another one.
struct Step: Hashable {
    var index: Int
    var place: Place
}

/// What the app asks before it does something.
struct Asking: ViewModifier {
    let model: AppModel
    var canAsk = true

    func body(content: Content) -> some View {
        content.alert(
            Text(verbatim: model.question?.title ?? ""),
            // Only its buttons answer: the system may close it before it does what the button says.
            isPresented: Binding {
                canAsk && model.question != nil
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
