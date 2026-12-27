import SwiftUI

/// A field in the details. It takes as many lines as its text needs, at any size of text.
struct EntryField: View {
    /// What assistive technology calls it.
    let name: String
    let prompt: String
    @Binding var text: String
    /// What stands there while nobody is in the field, where that is less than its text. The field still holds all of it:
    /// a text that changed just as the person comes could be written back by the system, and saved.
    var short: String?
    /// Whether Return ends the entry.
    let isOneLine: Bool
    let isFocused: Bool
    /// Gets each text, but without a word that an input method has not finished.
    let enter: (String) -> Void
    var submit: () -> Void = {}
    @State private var isInAWord = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        field
            // An empty one keeps its height when the person sets another size, and cuts its prompt.
            .id(size)
            .accessibilityLabel(Text(verbatim: name))
            .textFieldStyle(.plain)
            .foregroundStyle(short == nil ? AnyShapeStyle(.foreground) : AnyShapeStyle(.clear))
            .lineLimit(short == nil ? nil : 1)
            .overlay(alignment: .topLeading) {
                if let short {
                    Text(verbatim: short).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onSubmit(submit)
            .onChange(of: text) { old, new in if isOneLine, isFocused { keepOneLine(old, new) } }
            // The word can become the text as it stands, of which no change tells.
            .task(id: isInAWord) {
                while isInAWord, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !InputMethod.isInAWord else { continue }
                    isInAWord = false
                    enter(text)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9).strokeBorder(.tint, lineWidth: isFocused ? 2 : 0)
            }
    }

    private var entry: Binding<String> {
        Binding {
            text
        } set: { new in
            guard new != text else { return }
            text = new
            isInAWord = InputMethod.isInAWord
            if !isInAWord { enter(new) }
        }
    }

    @ViewBuilder private var field: some View {
        #if os(macOS)
            if isOneLine {
                line
            } else {
                // In a field of several lines, Return would end the entry on a Mac.
                TextEditor(text: entry)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .scrollDisabled(true)
                    .fixedSize(horizontal: false, vertical: true)
                    // The system's editor begins its lines further in than a field.
                    .padding(.horizontal, -5)
                    .background(alignment: .topLeading) {
                        if text.isEmpty { Text(verbatim: prompt).foregroundStyle(.tertiary) }
                    }
            }
        #else
            line
        #endif
    }

    private var line: some View {
        TextField(text: entry, prompt: Text(verbatim: prompt), axis: .vertical) { Text(verbatim: name) }
            .labelsHidden()
            .submitLabel(isOneLine ? .done : .return)
    }

    /// On an iPhone and an iPad Return comes as a new line. What is pasted becomes one line.
    private func keepOneLine(_ old: String, _ new: String) {
        guard new.count(where: \.isNewline) > old.count(where: \.isNewline) else { return }
        let added = new.dropFirst(old.commonPrefix(with: new, options: .literal).count)
        let isReturn = added.first?.isNewline == true && old.hasSuffix(added.dropFirst())
        text = isReturn ? old : String(new.map { $0.isNewline ? " " : $0 })
        enter(text)
        if isReturn { submit() }
    }
}

/// The input method of the field in which the person is, such as the one for Zhuyin.
@MainActor enum InputMethod {
    /// Whether it still marks a word, which is not finished then.
    static var isInAWord: Bool {
        #if os(macOS)
            field != nil
        #else
            (UIResponder.first as? any UITextInput)?.markedTextRange != nil
        #endif
    }

    /// Whether the cursor is in a field.
    static var isInAField: Bool {
        #if os(macOS)
            (NSApp.keyWindow?.firstResponder as? NSText)?.isEditable == true
        #else
            UIResponder.first is any UITextInput
        #endif
    }

    /// What the field holds once its word is finished, for a person who leaves the field without a touch on another one: a
    /// tap on the photo, or a swipe. The input method finishes its word as the keyboard goes, which would be too late.
    /// On a Mac the word stands in the field as it will stay, but the field tells of it only once it is finished.
    static func finished(_ text: String) -> String {
        #if os(iOS)
            guard isInAWord, let field = UIResponder.first, let input = field as? any UITextInput else { return text }
            field.resignFirstResponder()
            let all = input.textRange(from: input.beginningOfDocument, to: input.endOfDocument)
            return all.flatMap(input.text) ?? text
        #else
            return field?.string ?? text
        #endif
    }

    #if os(macOS)
        /// The field with the word. Not one of a sheet: the settings can lie over a field in which the person still is.
        private static var field: NSTextView? {
            NSApp.windows.lazy.filter { !$0.isSheet }.compactMap { $0.firstResponder as? NSTextView }
                .first { $0.hasMarkedText() }
        }
    #endif
}

#if os(iOS)
    extension UIResponder {
        /// The one that has the keyboard. The system tells it only by where an action arrives that is sent to nobody.
        fileprivate static var first: UIResponder? {
            found = nil
            UIApplication.shared.sendAction(#selector(noteFirst), to: nil, from: nil, for: nil)
            return found
        }

        private static weak var found: UIResponder?

        @objc private func noteFirst() { Self.found = self }
    }
#endif
