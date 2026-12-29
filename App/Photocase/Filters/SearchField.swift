import PhotocaseAppModel
import SwiftUI

extension View {
    /// The system's search field for the photos of a place, and what is offered under it.
    /// - Parameter isThere: Whether the place has one at all, which it never gets or loses.
    @ViewBuilder func searchField(_ model: AppModel, _ cursor: SearchCursor, isTop: Bool, isThere: Bool) -> some View {
        #if os(macOS)
            // Behind the grid, which stays as it is when the field goes: an open photo has the bar of the window.
            background {
                if model.viewer == nil { Color.clear.modifier(SearchField(model: model, cursor: cursor, isTop: isTop)) }
            }
        #else
            if isThere { modifier(SearchField(model: model, cursor: cursor, isTop: isTop)) } else { self }
        #endif
    }
}

/// The last request for the cursor that a field has met (`AppModel.searchRequest`). The field of `搜尋` may be made only
/// after a person asked for it.
@MainActor final class SearchCursor { fileprivate var met = 0 }

private struct SearchField: ViewModifier {
    let model: AppModel
    let cursor: SearchCursor
    let isTop: Bool
    @State private var isOpen = false
    @State private var typing = Typing()
    @FocusState private var hasCursor: Bool

    func body(content: Content) -> some View {
        content
            #if os(iOS)
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    if isNarrow, hasCursor, !model.suggestions.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) { suggestions.buttonStyle(.glass) }.padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }
                        .scrollIndicators(.never)
                    }
                }
            #endif
            .searchable(
                text: Binding {
                    model.searchText
                } set: {
                    typing.enter($0, in: model)
                },
                isPresented: $isOpen, prompt: Text(verbatim: model.searchPrompt)
            )
            .searchFocused($hasCursor)
            #if os(iOS)
                // The title and the capsules stay while a person types.
                .searchPresentationToolbarBehavior(isNarrow ? .avoidHidingContent : .automatic)
            #endif
            .searchSuggestions { if !isNarrow { suggestions } }
            .onSubmit(of: .search) {
                typing.enter(model.searchText, in: model)
                model.submitSearch()
            }
            .onChange(of: model.searchRequest, initial: true) {
                guard isTop, model.searchRequest != cursor.met else { return }
                cursor.met = model.searchRequest
                (isOpen, hasCursor) = (true, true)
            }
            #if os(iOS)
                .onChange(of: model.isSelecting) {
                    guard isNarrow else { return }
                    // The field goes with the tabs, and the keyboard would stay.
                    hasCursor = false
                    if !model.isSelecting, isTop, !model.searchText.isEmpty {
                        Task { await UISearchController.comeBackWithTabs() }
                    }
                }
            #endif
            // An open photo lies over the field, and the keyboard would lie over the photo.
            .onChange(of: model.viewer == nil) { hasCursor = false }
    }

    /// The system would lay the suggestions over the whole of a narrow window, with the photos and their number. The
    /// examples are on its page (`SearchExamples`).
    private var isNarrow: Bool { model.tab != nil }

    /// The example with what it finds, as one text: the system's list on an iPad shows no second one.
    private func text(of example: SearchExample) -> Text {
        #if os(macOS)
            // Its list may have room for one line only.
            let gap = "  "
        #else
            let gap = "\n"
        #endif
        var meaning = AttributedString(gap + example.meaning)
        (meaning.font, meaning.foregroundColor) = (.caption, .secondary)
        return Text(AttributedString(example.text) + meaning)
    }

    /// The tags and folders that are suggested, or the examples while nothing is typed: there are never both.
    @ViewBuilder private var suggestions: some View {
        ForEach(model.searchExamples, id: \.text) { example in
            Button {
                model.accept(example)
            } label: {
                Label {
                    text(of: example)
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            }
        }
        // A tag and a folder can have one title.
        ForEach(model.suggestions, id: \.self) { suggestion in
            Button {
                model.accept(suggestion)
                // No keyboard lies over the photos of a folder that was chosen.
                if case .folder = suggestion.place { hasCursor = false }
            } label: {
                Label {
                    Text(verbatim: suggestion.title)
                } icon: {
                    Image(systemName: suggestion.symbol)
                }
            }
            .accessibilityLabel(suggestion.spokenTitle)
        }
    }
}

#if os(iOS)
    /// Keeps what stands at the lower edge above the field of `搜尋`, which lies over it at the keyboard: the system leaves
    /// room for the keyboard alone.
    struct RoomForSearchField: ViewModifier {
        let isThere: Bool
        /// Where the keyboard begins.
        @State private var end = 0.0
        @State private var room = 0.0

        func body(content: Content) -> some View {
            content
                .safeAreaPadding(.bottom, room)
                .onGeometryChange(for: Double.self) {
                    $0.frame(in: .global).maxY
                } action: {
                    end = $0
                }
                .task(id: end) {
                    // Again once the field is in its place.
                    for wait in [0, 100, 400] {
                        try? await Task.sleep(for: .milliseconds(wait))
                        if Task.isCancelled { return }
                        let field = (isThere ? UIResponder.first as? UITextField : nil).map {
                            $0.convert($0.bounds, to: nil).minY
                        }
                        // On an iPad it is at the upper edge.
                        room = field.map { (0..<120).contains(end - $0) ? end - $0 : 0 } ?? 0
                    }
                }
        }
    }

    /// The page of `搜尋` while nothing is typed: what a search text can be, and what each finds (FILTERBAR-18.1).
    struct SearchExamples: View {
        let model: AppModel

        var body: some View {
            List {
                ForEach(model.searchExamples, id: \.text) { example in
                    Button {
                        model.accept(example)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: example.text).foregroundStyle(.primary)
                                Text(verbatim: example.meaning).font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
        }
    }
#endif

/// Tells the model what is typed, and whether an input method is still at work there, as the system's field knows.
@MainActor private final class Typing {
    private var waiting: Task<Void, Never>?

    func enter(_ text: String, in model: AppModel) {
        waiting?.cancel()
        model.search(text, isFinished: !Self.isUnfinished)
        guard Self.isUnfinished else { return }
        // Nothing tells when the word is finished without another change, or when the cursor leaves the field.
        waiting = Task {
            while Self.isUnfinished {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
            }
            model.search(model.searchText)
        }
    }

    private static var isUnfinished: Bool {
        #if os(macOS)
            (NSApp.keyWindow?.firstResponder as? NSTextInputClient)?.hasMarkedText() == true
        #else
            (UIResponder.first as? UITextInput)?.markedTextRange != nil
        #endif
    }
}

#if os(iOS)
    extension UISearchController {
        /// The field of `搜尋`, which goes with the tabs while a person selects. The system does not bring it back with them
        /// (iOS 27.2), and the text would narrow the photos down unseen. It does so only where the tab is chosen.
        fileprivate static func comeBackWithTabs() async {
            // Until the tabs are there.
            try? await Task.sleep(for: .milliseconds(300))
            func all(_ controller: UIViewController) -> [UIViewController] {
                [controller] + controller.children.flatMap(all)
            }
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            for place in scenes.compactMap({ $0.keyWindow?.rootViewController }).flatMap(all) {
                guard let field = place.navigationItem.searchController?.searchBar.searchTextField, field.window == nil,
                    let bar = place.tabBarController, let tab = bar.selectedTab as? UISearchTab
                else { continue }
                bar.selectedTab = bar.tabs.first
                bar.selectedTab = tab
                // The cursor comes with it, a moment later, and nobody asked for the keyboard.
                for _ in 0..<50 where !field.isFirstResponder { try? await Task.sleep(for: .milliseconds(10)) }
                field.resignFirstResponder()
            }
        }
    }

    extension UIResponder {
        private static weak var found: UIResponder?

        /// The one that the keyboard writes into.
        fileprivate static var first: UIResponder? {
            found = nil
            UIApplication.shared.sendAction(#selector(answerAsFirst), to: nil, from: nil, for: nil)
            return found
        }

        @objc private func answerAsFirst() { Self.found = self }
    }
#endif
