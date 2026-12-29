import PhotocaseAppModel
import SwiftUI

extension View {
    /// The system's search field for the photos of a place, and what is offered under it.
    @ViewBuilder func searchField(_ model: AppModel, isTop: Bool) -> some View {
        #if os(macOS)
            // Behind the grid, which stays as it is when the field goes: an open photo has the bar of the window.
            background {
                if model.viewer == nil { Color.clear.modifier(SearchField(model: model, isTop: isTop)) }
            }
        #else
            modifier(SearchField(model: model, isTop: isTop))
        #endif
    }
}

private struct SearchField: ViewModifier {
    let model: AppModel
    let isTop: Bool
    @State private var isOpen = false
    @State private var typing = Typing()
    @FocusState private var hasCursor: Bool
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var width
    #endif

    func body(content: Content) -> some View {
        content
            #if os(iOS)
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    if isNarrow, hasCursor, !model.suggestions.isEmpty || !model.searchExamples.isEmpty {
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
                isPresented: $isOpen, placement: placement, prompt: Text("搜尋")
            )
            .searchFocused($hasCursor)
            .searchSuggestions { if !isNarrow { suggestions } }
            .onSubmit(of: .search) {
                typing.enter(model.searchText, in: model)
                model.submitSearch()
            }
            .onChange(of: model.searchRequest) { if isTop { (isOpen, hasCursor) = (true, true) } }
            // An open photo lies over the field, and the keyboard would lie over the photo.
            .onChange(of: model.viewer == nil) { hasCursor = false }
    }

    /// The system would lay the suggestions over the whole of a narrow window, with the photos and their number.
    private var isNarrow: Bool {
        #if os(iOS)
            width == .compact
        #else
            false
        #endif
    }

    /// In a narrow window of an iPad the system's own place is gone while the photos are scrolled, and stays so.
    private var placement: SearchFieldPlacement {
        #if os(iOS)
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            if isPad, isNarrow { return .navigationBarDrawer(displayMode: .always) }
        #endif
        return .automatic
    }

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
