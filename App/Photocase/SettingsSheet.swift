import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// The organizing rules of the open library.
struct SettingsSheet: View {
    let model: AppModel
    /// What the sheet still shows while it closes.
    @State private var last: SettingsScreen?

    var body: some View {
        NavigationStack {
            if let settings = model.settings ?? last {
                SettingsForm(model: model, settings: settings)
            }
        }
        .onChange(of: model.settings, initial: true) { last = model.settings ?? last }
        #if os(macOS)
            .frame(width: 560, height: 640)
        #endif
    }
}

private struct SettingsForm: View {
    let model: AppModel
    let settings: SettingsScreen

    var body: some View {
        Form {
            Group { rules }.disabled(!settings.canEnter)
        }
        .formStyle(.grouped)
        // Seen wherever the form is scrolled to.
        .safeAreaInset(edge: .bottom, spacing: 0) { Messages(model: model) }
        .autocorrectionDisabled()
        .navigationTitle("設定")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { model.closeSettings() }
                    .help("關閉設定，不儲存")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("儲存") { model.saveSettings() }
                    .disabled(!settings.canSave)
                    .help("把更動過的設定存進照片庫")
            }
        }
    }

    @ViewBuilder private var rules: some View {
        Section {
            Picker("分法", selection: rule(\.folderRule)) {
                ForEach(settings.folderRules, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
                if !settings.folderRules.contains(where: { $0.value == settings.rules.folderRule }) {
                    Text("自訂").tag(settings.rules.folderRule)
                }
            }
            RuleField(title: "規則", text: rule(\.folderRule))
        } header: {
            Text("資料夾規則")
        } footer: {
            Text(verbatim: settings.help.folderRule)
        }
        Section {
            RuleField(title: "截圖與文件放在", text: rule(\.screenshotsFolderRule))
        } header: {
            // Only a Mac writes the name of a field beside it.
            #if os(iOS)
                Text("截圖與文件放在")
            #endif
        } footer: {
            Text(verbatim: settings.help.screenshotsFolderRule)
        }
        Section {
            Toggle("整理時改檔名", isOn: rule(\.renaming))
            RuleField(title: "檔名規則", text: rule(\.filenameRule))
        } header: {
            Text("檔名")
        } footer: {
            Text(verbatim: settings.help.filenameRule)
        }
        restrictedTags
        Section {
            TextField("給 AI 的說明", text: rule(\.agentInstructions), axis: .vertical)
                .labelsHidden()
                .lineLimit(3...)
        } header: {
            Text("給 AI 的說明")
        } footer: {
            Text("AI 整理照片時會照這些規則和說明做。")
        }
    }

    private var restrictedTags: some View {
        Section {
            ForEach(settings.restrictedTags, id: \.tag) { row in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: row.title)
                        if let detail = row.detail {
                            Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button {
                        model.takeOffRestriction(of: row.tag)
                    } label: {
                        Label {
                            Text(verbatim: row.help)
                        } icon: {
                            Image(systemName: "minus.circle")
                        }
                        .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .help(Text(verbatim: row.help))
                }
            }
            // Without a symbol: beside one, a phone cuts off a text of two lines, as large letters make it.
            Menu("加入私密標籤") {
                TagChoices(rows: settings.tagsToRestrict) { model.restrict($0) }
            }
            .help("選一個分類或標籤，把有它的照片當作私密照片")
            if let photosToShow = settings.photosToShow {
                Label {
                    Text(verbatim: photosToShow)
                } icon: {
                    Image(systemName: "eye").foregroundStyle(.orange)
                }
            }
        } header: {
            Text("私密標籤")
        } footer: {
            Text("「隱藏私密照片」打開時，不會顯示有這些標籤的照片，也不會顯示標籤在這些分類裡的照片。")
        }
    }

    private func rule<Value>(_ field: WritableKeyPath<OrganizingRules, Value> & Sendable) -> Binding<Value> {
        Binding {
            settings.rules[keyPath: field]
        } set: { value in
            model.enterSettings { $0[keyPath: field] = value }
        }
    }
}

/// A rule is one line, which takes several on the screen where it is long or the text large.
private struct RuleField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    @FocusState private var isEntering: Bool

    var body: some View {
        TextField(title, text: $text, axis: .vertical)
            .focused($isEntering)
            .submitLabel(.done)
            .onChange(of: text) {
                // Return ends the entry, and what is pasted becomes one line.
                guard text.contains(where: \.isNewline) else { return }
                text.removeAll(where: \.isNewline)
                isEntering = false
            }
    }
}

/// The categories and the tags, each category as a menu of its own with itself on top.
private struct TagChoices: View {
    let rows: [PlaceRow]
    let choose: (TagPath) -> Void

    var body: some View {
        ForEach(rows, id: \.place) { row in
            if case .tag(let tag) = row.place {
                if row.inside.isEmpty {
                    Button {
                        choose(tag)
                    } label: {
                        Text(verbatim: row.title)
                    }
                } else {
                    Menu {
                        Button("整個「\(row.title)」") { choose(tag) }
                        Divider()
                        TagChoices(rows: row.inside, choose: choose)
                    } label: {
                        Text(verbatim: row.title)
                    }
                }
            }
        }
    }
}
