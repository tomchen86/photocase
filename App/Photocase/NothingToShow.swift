import PhotocaseAppModel
import SwiftUI

/// What is in the place of the photos, and of the cards of `選集`, while nothing of a library can be shown.
struct NothingToShow: View {
    let model: AppModel
    let picker: FolderPicker

    var body: some View {
        switch model.main {
        case .noLibrary:
            ContentUnavailableView {
                Label("還沒有照片庫", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("照片庫就是一個放照片的資料夾，可以加入好幾個。照片留在原來的地方，不會搬動，也不會更動。")
            } actions: {
                CommandButton(model: model, command: .addLibrary) { picker.open(to: .add) }
                    .buttonStyle(.borderedProminent)
            }
        case .reading(let text):
            // There also without a text: with no view here, `Messages` would have none to stand below.
            Text(verbatim: text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(32)
        case .unavailable(let text):
            // It scrolls where the text is larger than the screen.
            ViewThatFits(in: .vertical) {
                explanation(text)
                ScrollView { explanation(text) }
            }
        case .photos, .allTags: EmptyView()
        }
    }

    private func explanation(_ text: String) -> some View {
        ContentUnavailableView {
            Label("現在看不到照片", systemImage: "exclamationmark.triangle")
        } description: {
            Text(verbatim: text)
        } actions: {
            Button("再試一次") { model.tryAgain() }
                .buttonStyle(.borderedProminent)
                .help("再打開這個照片庫一次")
            if model.canOpenWithoutFile {
                Button("不等它就打開") { model.openWithoutFile() }
                    .help("不等缺少的那個檔案，現在就打開這個照片庫")
            }
            if let library = model.libraries.first(where: \.isOpen) {
                Button("找出資料夾…") { picker.open(to: .locate(library.id)) }
                    .help("選這個照片庫的資料夾現在的位置")
                RemoveLibrary(model: model)
            }
        }
    }
}
