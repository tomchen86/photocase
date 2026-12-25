import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The form for a new category or tag, or for another name or place of one.
struct TagSheet: View {
    let model: AppModel
    /// What the sheet still shows while it closes.
    @State private var last: TagForm?

    var body: some View {
        NavigationStack {
            if let form = model.tagForm ?? last { TagFormView(model: model, form: form) }
        }
        .onChange(of: model.tagForm, initial: true) { last = model.tagForm ?? last }
        // A name in it can be a private one.
        .onChange(of: model.state(of: .hideRestricted).isOn) { last = model.tagForm }
        .modifier(Asking(model: model))
        #if os(macOS)
            .frame(width: 440, height: 380)
        #endif
    }
}

private struct TagFormView: View {
    let model: AppModel
    let form: TagForm
    /// Whether the field for the name has the keys, or on a Mac the list of the categories.
    @FocusState private var hasKeys: Bool

    private var isMove: Bool {
        if case .move = form.kind { true } else { false }
    }

    var body: some View {
        Group {
            #if os(macOS)
                if isMove {
                    CategoryList(model: model, form: form) { texts }.focused($hasKeys)
                } else {
                    entries
                }
            #else
                entries
            #endif
        }
        .disabled(!form.canEnter)
        .safeAreaInset(edge: .bottom, spacing: 0) { Messages(model: model) }
        .autocorrectionDisabled()
        // After a question too, for which the field was off.
        .onChange(of: form.canEnter, initial: true) { hasKeys = form.canEnter }
        .navigationTitle(Text(verbatim: form.title))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { model.closeTagForm() }
                    .help("關閉，不更動")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    model.saveTagForm()
                } label: {
                    Text(verbatim: form.agree)
                }
                .disabled(!form.canSave)
                .help(Text(verbatim: form.title))
            }
        }
    }

    private var entries: some View {
        Form {
            if isMove {
                Section {
                    CategoryLines(model: model, form: form)
                } header: {
                    texts
                }
            } else {
                Section {
                    TextField("名稱", text: name).focused($hasKeys).submitLabel(.done)
                        .onSubmit { model.saveTagForm() }
                } footer: {
                    texts
                }
                if !form.categories.isEmpty { Section { category } }
            }
        }
        .formStyle(.grouped)
    }

    private var name: Binding<String> {
        Binding {
            form.name
        } set: {
            // What the field had last can come once more when it is turned off.
            if $0 != form.name { model.enterTag(name: $0) }
        }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = form.problem {
                Text(verbatim: problem).foregroundStyle(.red)
            }
            if let text = form.text { Text(verbatim: text) }
        }
        .font(.callout).textCase(nil)
    }

    private var category: some View {
        Picker(
            "放在",
            selection: Binding {
                form.category
            } set: {
                model.enterTag(category: $0)
            }
        ) {
            ForEach(form.categories, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
        }
    }
}

/// Where a category or a tag can be moved, as lines of a form. None has a tick until the person has chosen.
private struct CategoryLines: View {
    let model: AppModel
    let form: TagForm

    var body: some View {
        ForEach(form.categories, id: \.value) { choice in
            let isChosen = choice.value == form.category
            Button {
                model.enterTag(category: choice.value)
            } label: {
                HStack {
                    Text(verbatim: choice.title).foregroundStyle(Color.primary)
                    Spacer()
                    if isChosen { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
                .contentShape(.rect)
            }
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
    }
}

#if os(macOS)
    /// The same as a list, which the arrow keys go through.
    private struct CategoryList<Texts: View>: View {
        let model: AppModel
        let form: TagForm
        @ViewBuilder let texts: Texts

        var body: some View {
            List(selection: chosen) {
                Section {
                    ForEach(form.categories, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
                } header: {
                    texts
                }
            }
        }

        /// The outer nil is that nothing is chosen yet, and the inner one that it goes into no category.
        private var chosen: Binding<TagPath??> {
            Binding {
                form.categories.contains { $0.value == form.category } ? .some(form.category) : nil
            } set: {
                if let category = $0 { model.enterTag(category: category) }
            }
        }
    }
#endif
