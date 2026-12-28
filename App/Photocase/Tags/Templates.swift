import PhotocaseAppModel
import PhotocaseCore
import SwiftUI
import UniformTypeIdentifiers

/// What can be done with templates, as the lines of a menu.
struct TemplateLines: View {
    let model: AppModel
    let picker: FolderPicker

    var body: some View {
        // The same as for importing one, by which nothing takes the place of what a person is typing or is asked.
        let isOff = !model.state(of: .importTemplate).isEnabled
        Section("套用範本") {
            ForEach(model.templates) { template in
                Button {
                    model.applyTemplate(template.id)
                } label: {
                    TemplateName(template: template)
                }
            }
        }
        .disabled(isOff)
        Section {
            CommandButton(model: model, command: .saveAsTemplate, symbol: "square.and.arrow.down")
            CommandButton(model: model, command: .importTemplate, symbol: "tray.and.arrow.down") {
                picker.open(to: .importTemplate)
            }
            let shared = model.templates.filter(\.canBeShared)
            if !shared.isEmpty {
                Menu {
                    ForEach(shared) { template in
                        Button {
                            model.shareTemplate(template.id)
                        } label: {
                            Text(verbatim: template.title)
                            if let library = template.detail { Text("存在「\(library)」") }
                        }
                    }
                } label: {
                    Label("分享範本檔", systemImage: "square.and.arrow.up")
                }
                .disabled(isOff)
                .help("把一個範本的檔案傳給別人")
            }
            let changed = model.templates.filter(\.canBeChanged)
            if !changed.isEmpty {
                Menu {
                    ForEach(changed) { template in
                        Button {
                            model.renameTemplate(template.id)
                        } label: {
                            Text(verbatim: template.title)
                        }
                    }
                } label: {
                    Label("重新命名範本", systemImage: "pencil")
                }
                .disabled(isOff)
                .help("給存在這個照片庫的範本另一個名稱")
                Menu {
                    ForEach(changed) { template in
                        Button(role: .destructive) {
                            model.deleteTemplate(template.id)
                        } label: {
                            Text(verbatim: template.title)
                        }
                    }
                } label: {
                    Label("刪除範本", systemImage: "trash")
                }
                .disabled(isOff)
                .help("刪除存在這個照片庫的範本，會先問過")
            }
        }
    }
}

/// The name of a template, and under it where it is saved and its categories.
private struct TemplateName: View {
    let template: TemplateRow

    var body: some View {
        Text(verbatim: template.title)
        if let library = template.detail {
            if template.text.isEmpty { Text("存在「\(library)」") } else { Text("存在「\(library)」 · \(template.text)") }
        } else if !template.text.isEmpty {
            Text(verbatim: template.text)
        }
    }
}

/// The templates as buttons, for a library that has no tags yet.
struct TemplatesToStartFrom: View {
    let model: AppModel

    var body: some View {
        Text("或是選一個範本開始，之後都可以自己改：").foregroundStyle(.secondary).padding(.top, 8)
        ForEach(model.templates) { template in
            Button {
                model.applyTemplate(template.id)
            } label: {
                VStack { TemplateName(template: template) }.padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .help("把這個範本的分類和標籤加進照片庫，會先問過")
        }
        .disabled(!model.state(of: .importTemplate).isEnabled)
    }
}

// MARK: - Sheets

/// What is asked or entered about templates, one at a time.
enum TemplateSheet: Equatable {
    case newLibrary(Question)
    case apply(TemplateQuestion)
    /// A question that is too long for the system's alert: on a Mac that grows out of the screen.
    case long(Question)
    case save(TemplateForm)
    case share(URL)

    var isShort: Bool {
        switch self {
        case .newLibrary, .apply, .long: false
        case .save, .share: true
        }
    }
}

extension AppModel {
    var templateSheet: TemplateSheet? {
        if let question {
            if newLibraryTemplate != nil { return .newLibrary(question) }
            // Over the form for a tag, or the details of a photo, these ask.
            return question.text.count > 400 && tagForm == nil && viewer?.details == nil ? .long(question) : nil
        }
        if let templateQuestion { return .apply(templateQuestion) }
        if let templateForm { return .save(templateForm) }
        return sharedTemplate.map { .share($0) }
    }

    fileprivate func close(_ sheet: TemplateSheet) {
        switch sheet {
        case .newLibrary, .long: answer(agree: false)
        case .apply: answerTemplate(nil)
        case .save: closeTemplateForm()
        case .share: endSharing()
        }
    }
}

struct TemplateSheets: ViewModifier {
    let model: AppModel
    /// What the sheet still shows while it closes.
    @State private var last: TemplateSheet?

    func body(content: Content) -> some View {
        // Read in the body, so that this view follows it.
        let sheet = model.templateSheet
        content.sheet(
            isPresented: Binding {
                sheet != nil
            } set: {
                if !$0, let sheet = model.templateSheet { model.close(sheet) }
            }
        ) {
            Group {
                switch model.templateSheet ?? last {
                case .newLibrary(let question): NewLibraryView(model: model, question: question)
                case .apply(let question):
                    QuestionView(
                        title: question.title, text: question.text,
                        choices: question.uses.map { use in (use.title, { model.answerTemplate(use.value) }) }
                    ) { model.answerTemplate(nil) }
                case .long(let question):
                    QuestionView(
                        title: question.title, text: question.text,
                        choices: [(question.agree, { model.answer(agree: true) })]
                    ) { model.answer(agree: false) }
                case .save(let form): TemplateFormView(model: model, form: form)
                case .share(let file): SharingView(model: model, file: file)
                case nil: EmptyView()
                }
            }
            .onChange(of: model.templateSheet, initial: true) { last = model.templateSheet ?? last }
            // A name in it can be a private one.
            .onChange(of: model.state(of: .hideRestricted).isOn) { last = model.templateSheet }
            #if os(macOS)
                .frame(width: 480, height: (model.templateSheet ?? last)?.isShort == true ? 300 : 560)
            #endif
        }
    }
}

/// A question that can be long, with its answers under it: what somebody else tells an agent is read before.
private struct QuestionView: View {
    let title: String
    let text: String
    let choices: [(title: String, act: () -> Void)]
    let cancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section { LongText(title: title, text: text) }
                Section {
                    ForEach(choices, id: \.title) { choice in
                        Button(action: choice.act) { Text(verbatim: choice.title) }
                    }
                }
            }
            .formStyle(.grouped)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", action: cancel).help("關閉，不更動")
                }
            }
        }
    }
}

/// Lines of a form with a text of any length. One line as high as a book could not be drawn.
private struct LongText: View {
    let title: String
    let text: String

    var body: some View {
        let pieces = Self.pieces(of: text)
        Group {
            Text(verbatim: title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(pieces.indices, id: \.self) { index in
                // No room between two of them, which would look like an empty line of the text.
                Text(verbatim: pieces[index])
                    .listRowInsets(.top, index == 0 ? nil : 0)
                    .listRowInsets(.bottom, index == pieces.count - 1 ? nil : 0)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .listRowSeparator(.hidden)
    }

    /// Cuts at the end of a line where there is one.
    private static func pieces(of text: String) -> [String] {
        var pieces: [String] = []
        var rest = text.unicodeScalars[...]
        while !rest.isEmpty {
            let most = rest.prefix(1500)
            let isLast = most.endIndex == rest.endIndex
            let line = isLast ? nil : most.lastIndex(of: "\n")
            pieces.append(String(rest[..<(line ?? most.endIndex)]))
            rest = rest[(line.map { rest.index(after: $0) } ?? most.endIndex)...]
        }
        return pieces
    }
}

/// Asks whether to make a library, and from which template.
private struct NewLibraryView: View {
    let model: AppModel
    let question: Question
    @State private var isImporting = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                choices
                    // What is new in the text is at its beginning.
                    .onChange(of: question.text) { reader.scrollTo(0, anchor: .top) }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                if case .success(let file) = result { model.importTemplate(file) }
            }
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { model.answer(agree: false) }
                        .help("關閉，不更動")
                }
                #if os(macOS)
                    ToolbarItem { importing.labelStyle(.titleAndIcon) }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        model.answer(agree: true)
                    } label: {
                        Text(verbatim: question.agree)
                    }
                    .help("用選好的範本，把這個資料夾變成照片庫")
                }
            }
        }
    }

    private var importing: some View {
        Button("匯入範本檔…", systemImage: "tray.and.arrow.down") { isImporting = true }
            .help("用別人給的範本檔")
    }

    private var text: some View {
        LongText(title: question.title, text: question.text).id(0)
    }

    #if os(macOS)
        /// The arrow keys go through the templates.
        private var choices: some View {
            List(
                selection: Binding {
                    model.newLibraryTemplate
                } set: {
                    if let template = $0 { model.chooseTemplate(template) }
                }
            ) {
                Section { text.selectionDisabled() }
                Section("範本") {
                    ForEach(model.templates) { template in
                        VStack(alignment: .leading) { TemplateName(template: template) }.tag(template.id)
                    }
                }
            }
        }
    #else
        private var choices: some View {
            Form {
                Section { text }
                Section("範本") {
                    ForEach(model.templates) { template in line(template) }
                    importing
                }
            }
        }

        private func line(_ template: TemplateRow) -> some View {
            let isChosen = template.id == model.newLibraryTemplate
            return Button {
                model.chooseTemplate(template.id)
            } label: {
                HStack {
                    VStack(alignment: .leading) { TemplateName(template: template) }.foregroundStyle(Color.primary)
                    Spacer()
                    if isChosen { Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true) }
                }
                .contentShape(.rect)
            }
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
    #endif
}

/// The form for the name of a template.
private struct TemplateFormView: View {
    let model: AppModel
    let form: TemplateForm
    @FocusState private var hasKeys: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(
                        "名稱",
                        text: Binding {
                            form.name
                        } set: {
                            if $0 != form.name { model.enterTemplate(name: $0) }
                        }
                    )
                    .focused($hasKeys).submitLabel(.done)
                    .onSubmit { model.saveTemplateForm() }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let note = form.note {
                            Text(verbatim: note).foregroundStyle(form.canSave ? Color.primary : .red)
                        }
                        Text(verbatim: form.text)
                    }
                    .font(.callout).textCase(nil)
                }
            }
            .formStyle(.grouped)
            .autocorrectionDisabled()
            .onAppear { hasKeys = true }
            .navigationTitle(Text(verbatim: form.title))
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { model.closeTemplateForm() }
                        .help("關閉，不更動")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        model.saveTemplateForm()
                    } label: {
                        Text(verbatim: form.agree)
                    }
                    .disabled(!form.canSave)
                    .help(Text(verbatim: form.title))
                }
            }
        }
    }
}

// MARK: - Sharing

#if os(iOS)
    /// The system's sharing.
    private struct SharingView: UIViewControllerRepresentable {
        let model: AppModel
        let file: URL

        func makeUIViewController(context: Context) -> UIActivityViewController {
            let sharing = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            sharing.completionWithItemsHandler = { [model] _, _, _, _ in model.endSharing() }
            return sharing
        }

        func updateUIViewController(_ sharing: UIActivityViewController, context: Context) {}
    }
#else
    /// The system's sharing, which on a Mac does not save a file.
    private struct SharingView: View {
        let model: AppModel
        let file: URL
        @State private var isSaving = false

        var body: some View {
            NavigationStack {
                ContentUnavailableView {
                    Label {
                        Text(verbatim: file.lastPathComponent)
                    } icon: {
                        Image(systemName: "doc")
                    }
                } actions: {
                    ShareLink(item: file).help("用系統的分享把這個檔案傳給別人")
                    Button("存成檔案…") { isSaving = true }.help("把這個檔案存到你選的資料夾")
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("完成") { model.endSharing() }.help("關閉") }
                }
            }
            .fileExporter(
                isPresented: $isSaving, document: try? CopiedFile(file), contentType: .json,
                defaultFilename: file.lastPathComponent
            ) { result in
                if case .success = result { model.endSharing() }
            }
        }
    }

    private struct CopiedFile: FileDocument {
        static let readableContentTypes = [UTType.json]
        private let contents: Data

        init(_ file: URL) throws { contents = try Data(contentsOf: file) }
        init(configuration: ReadConfiguration) throws { contents = configuration.file.regularFileContents ?? Data() }
        func fileWrapper(configuration: WriteConfiguration) -> FileWrapper {
            FileWrapper(regularFileWithContents: contents)
        }
    }
#endif
