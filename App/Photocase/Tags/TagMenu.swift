import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// What can be done with a category or a tag, as the lines of a menu.
struct TagMenu: View {
    let model: AppModel
    let item: TagPath
    var rename: ((TagPath) -> Void)?

    var body: some View {
        let items = model.tagMenu(on: .tag(item))
        // As the menus of the system have them, those that are alike together.
        ForEach(Array(Set(items.map(\.action.group))).sorted(), id: \.self) { group in
            Section {
                ForEach(items.filter { $0.action.group == group }, id: \.action) { line($0) }
            }
        }
    }

    @ViewBuilder private func line(_ line: TagMenuItem) -> some View {
        switch line.action {
        case .style:
            Menu {
                StyleChoices(model: model, category: item)
            } label: {
                Label(line.title, systemImage: line.action.symbol)
            }
        case .rename:
            button(line) {
                if let rename { rename(item) } else { model.perform(.rename, on: item) }
            }
        default: button(line) { model.perform(line.action, on: item) }
        }
    }

    private func button(_ line: TagMenuItem, action: @escaping () -> Void) -> some View {
        Button(role: line.action == .delete ? .destructive : nil, action: action) {
            Label(line.title, systemImage: line.action.symbol)
        }
    }
}

extension TagAction {
    var symbol: String {
        switch self {
        case .showPhotos: "photo.on.rectangle"
        case .addTag: "tag"
        case .addCategory: "square.stack.3d.up"
        case .pin: "pin"
        case .unpin: "pin.slash"
        case .style: "paintpalette"
        case .rename: "pencil"
        case .move: "arrow.turn.up.right"
        case .merge: "arrow.triangle.merge"
        case .delete: "trash"
        }
    }

    fileprivate var group: Int {
        switch self {
        case .showPhotos: 0
        case .addTag, .addCategory: 1
        case .pin, .unpin, .style: 2
        case .rename, .move, .merge: 3
        case .delete: 4
        }
    }
}

/// The colours and the icons for a top-level category, with a tick at those that it has.
private struct StyleChoices: View {
    let model: AppModel
    let category: TagPath

    var body: some View {
        if let menu = model.styleMenu(of: category) {
            Picker("顏色", selection: choice(\.color, of: menu)) {
                ForEach(menu.colors, id: \.value) { color in
                    Label {
                        Text(verbatim: color.title)
                    } icon: {
                        Swatch(color: Color(named: color.value), name: color.title)
                    }
                    .tag(Optional(color.value))
                }
            }
            .pickerStyle(.menu)
            Picker("圖示", selection: choice(\.icon, of: menu)) {
                ForEach(menu.icons, id: \.self) { icon in
                    Label(Self.names[icon] ?? "圖示", systemImage: icon).tag(Optional(icon))
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func choice(
        _ part: WritableKeyPath<CategoryStyle, String?> & Sendable, of menu: StyleMenu
    ) -> Binding<String?> {
        Binding {
            menu.style[keyPath: part]
        } set: { value in
            var style = menu.style
            style[keyPath: part] = value
            model.setStyle(style, of: category)
        }
    }

    private static let names: [String: LocalizedStringKey] = [
        "tag.fill": "標籤", "square.stack.fill": "疊起來的方塊", "books.vertical.fill": "書", "theatermasks.fill": "面具",
        "paintbrush.pointed.fill": "畫筆", "person.fill": "人", "person.2.fill": "兩個人", "tshirt.fill": "衣服",
        "sparkles": "閃光", "exclamationmark.shield.fill": "盾牌", "mappin.and.ellipse": "地圖上的位置",
        "mountain.2.fill": "山", "figure.walk": "走路的人", "leaf.fill": "葉子", "star.fill": "星星", "heart.fill": "愛心",
        "camera.fill": "相機", "film.fill": "影片", "gamecontroller.fill": "遊戲手把", "music.note": "音符",
        "pawprint.fill": "腳印", "fork.knife": "刀叉", "car.fill": "車", "house.fill": "房子", "calendar": "日曆",
    ]
}

/// A menu draws a symbol in its own colour, but a picture as it is. A picture without a name hides its whole line from
/// VoiceOver.
private struct Swatch: View {
    let color: Color
    let name: String

    var body: some View {
        Image(size: CGSize(width: 16, height: 16), label: Text(verbatim: name)) { context in
            context.fill(Path(ellipseIn: CGRect(x: 1, y: 1, width: 14, height: 14)), with: .color(color))
        }
    }
}

/// What the toolbar has on a page of All Tags.
struct TagTools: View {
    let model: AppModel
    let picker: FolderPicker
    let place: Place

    /// An iPhone has no room for it beside what an open category has.
    private var hasTemplates: Bool {
        #if os(macOS)
            true
        #else
            place == .allTags
        #endif
    }

    var body: some View {
        if hasTemplates {
            Menu {
                TemplateLines(model: model, picker: picker)
            } label: {
                Label("範本", systemImage: "square.grid.2x2")
            }
            .help("範本：套用到這個照片庫、把這個照片庫存成範本、匯入或分享範本檔")
        }
        if case .category(let category) = place {
            // The one of the two that can be done now.
            let pin = model.tagMenu(on: place).first { $0.action == .pin || $0.action == .unpin }
            Button {
                if let pin { model.perform(pin.action, on: category) }
            } label: {
                Label(pin?.title ?? "", systemImage: (pin?.action ?? .pin).symbol)
            }
            .disabled(pin == nil)
            .help(Text(verbatim: pin?.title ?? ""))
        }
        Menu {
            CommandButton(model: model, command: .addTag, symbol: TagAction.addTag.symbol)
            CommandButton(model: model, command: .addCategory, symbol: TagAction.addCategory.symbol)
        } label: {
            Label("新增", systemImage: "plus")
        }
        .disabled(!model.state(of: .addTag).isEnabled)
        .help("新增標籤或分類")
        if case .category(let category) = place {
            Menu {
                TagMenu(model: model, item: category)
            } label: {
                Label("更多", systemImage: "ellipsis")
            }
            .help("這個分類的名稱、位置、外觀等等")
        }
    }
}
