import PhotocaseAppModel
import PhotocaseCore
import SwiftUI

/// A command as a button or, where it can be on, a switch, with what it does for the pointer and for assistive
/// technology.
struct CommandButton: View {
    let model: AppModel
    let command: Command
    var symbol: String?
    /// Instead of the command's own, for a button that is named by what a press does.
    var title: String?
    /// Only the menu bar has the keys, so that each works once.
    var hasKey = false
    /// Off where the look of a switch that is on would say something else.
    var isSwitch = true
    /// What the view does itself, for a command that opens something of the system's.
    var action: (() -> Void)?

    var body: some View {
        let state = model.state(of: command)
        Group {
            if isSwitch, let isOn = state.isOn {
                Toggle(
                    isOn: Binding {
                        isOn
                    } set: { _ in
                        model.perform(command)
                    }
                ) { label(state) }
            } else {
                Button(action: action ?? { model.perform(command) }) { label(state) }
            }
        }
        .disabled(!state.isEnabled)
        .help(Text(verbatim: state.help))
        .keyboardShortcut(hasKey ? KeyboardShortcut(sign: state.key) : nil)
    }

    @ViewBuilder private func label(_ state: CommandState) -> some View {
        if let symbol {
            Label {
                Text(verbatim: title ?? state.title)
            } icon: {
                Image(systemName: symbol)
            }
        } else {
            Text(verbatim: title ?? state.title)
        }
    }
}

extension KeyboardShortcut {
    /// - Parameter sign: As `CommandState.key` has it, such as `⇧⌘H`.
    fileprivate init?(sign: String?) {
        let signs: [Character: SwiftUI.EventModifiers] = [
            "⌘": .command, "⌥": .option, "⇧": .shift, "⌃": .control,
        ]
        // A menu writes a minus sign, and the keyboard has a hyphen.
        let keys: [Substring: KeyEquivalent] = [
            "−": "-", "←": .leftArrow, "→": .rightArrow, "↓": .downArrow, "Space": .space,
        ]
        guard let sign, let first = sign.firstIndex(where: { signs[$0] == nil }) else { return nil }
        let modifiers = SwiftUI.EventModifiers(sign[..<first].compactMap { signs[$0] })
        let key = sign[first...]
        self.init(keys[key] ?? KeyEquivalent(Character(key.lowercased())), modifiers: modifiers)
    }
}

/// Its name and its symbol tell what a press does. It is never drawn as pressed (BROWSE-37.5).
struct SquareButton: View {
    let model: AppModel

    var body: some View {
        let isSquare = model.state(of: .square).isOn == true
        CommandButton(
            model: model, command: .square,
            symbol: isSquare ? "rectangle.arrowtriangle.2.outward" : "rectangle.arrowtriangle.2.inward",
            title: isSquare ? String(localized: "以完整比例顯示縮圖") : nil, isSwitch: false)
    }
}

/// The menu above the grid.
struct SortMenu: View {
    let model: AppModel
    /// Whether it has `篩選` too, as in a narrow window, where nothing else has it (BROWSE-37.5).
    var hasFilter = false

    var body: some View {
        let state = model.state(of: .sortMenu)
        Menu {
            SortChoices(model: model)
            if hasFilter { Section { CommandButton(model: model, command: .filter) } }
            Section {
                CommandButton(model: model, command: .includeSubfolders)
                CommandButton(model: model, command: .square)
                CommandButton(model: model, command: .playsAnimated)
                CommandButton(model: model, command: .hideRestricted)
            }
            Section {
                CommandButton(model: model, command: .larger, symbol: "plus.magnifyingglass")
                CommandButton(model: model, command: .smaller, symbol: "minus.magnifyingglass")
            }
        } label: {
            Label {
                if hasFilter { Text("排序與篩選") } else { Text(verbatim: state.title) }
            } icon: {
                Image(systemName: hasFilter ? "line.3.horizontal.decrease" : "arrow.up.arrow.down")
            }
        }
        .tint(hasFilter && model.isFiltered ? .accentColor : nil)
        .accessibilityValue(Text(verbatim: hasFilter ? model.filterText ?? "" : ""))
        .help(Text(verbatim: state.help))
    }
}

private struct SortChoices: View {
    let model: AppModel

    var body: some View {
        let menu = model.sortMenu
        Group {
            Picker(
                "排序方式",
                selection: Binding {
                    menu.order.key
                } set: {
                    model.sort(by: $0)
                }
            ) {
                ForEach(menu.keys, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
            }
            Picker(
                "順序",
                selection: Binding {
                    menu.order.ascending
                } set: {
                    model.sort(ascending: $0)
                }
            ) {
                ForEach(menu.directions, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
            }
        }
        .pickerStyle(.inline)
        .disabled(!model.state(of: .sortMenu).isEnabled)
        Section {
            CommandButton(model: model, command: .stackSets)
            // For the folder that is open (BROWSE-83.1).
            ForEach(model.setMenu, id: \.title) { item in
                Button {
                    if let place = model.places.last { model.choose(item.action, on: place) }
                } label: {
                    Label {
                        Text(verbatim: item.title)
                    } icon: {
                        Image(systemName: item.action.symbol)
                    }
                }
            }
        }
    }
}

/// The menu above the sidebar.
struct LibraryMenu: View {
    let model: AppModel
    let picker: FolderPicker
    var symbol = "books.vertical"

    var body: some View {
        let state = model.state(of: .libraryMenu)
        Menu {
            Libraries(model: model)
            Section {
                CommandButton(model: model, command: .addLibrary, symbol: "plus") { picker.open(to: .add) }
                RemoveLibrary(model: model)
            }
            #if os(iOS)
                Section { CommandButton(model: model, command: .settings, symbol: "gearshape") }
            #endif
        } label: {
            Label {
                Text(verbatim: state.title)
            } icon: {
                Image(systemName: symbol)
            }
        }
        .disabled(!state.isEnabled)
        .help(Text(verbatim: state.help))
    }
}

/// The libraries of the list, the open one with a tick.
private struct Libraries: View {
    let model: AppModel

    var body: some View {
        Section {
            ForEach(model.libraries) { library in
                Toggle(
                    isOn: Binding {
                        library.isOpen
                    } set: { _ in
                        model.open(library.id)
                    }
                ) {
                    Text(verbatim: library.name)
                    if library.isMissing {
                        // Also where only the folder above tells two libraries apart.
                        if let above = library.detail { Text("\(above)，打不開") } else { Text("打不開") }
                    } else if let above = library.detail {
                        Text(verbatim: above)
                    }
                    if library.isMissing { Image(systemName: "exclamationmark.triangle") }
                }
            }
        }
    }
}

/// The menu on a folder, a category, or a tag. It is empty, and so there is none, for any other place.
struct PlaceMenu: View {
    let model: AppModel
    let place: Place
    /// What renames the category or the tag where the menu is, instead of a sheet.
    var rename: ((TagPath) -> Void)?

    var body: some View {
        if let item = place.item { TagMenu(model: model, item: item, rename: rename) }
        ForEach(model.menu(on: place), id: \.action) { item in
            Button(item.title, systemImage: item.action.symbol) {
                #if os(macOS)
                    if item.action == .showInFinder {
                        return NSWorkspace.shared.activateFileViewerSelecting(item.files)
                    }
                #endif
                model.choose(item.action, on: place)
            }
        }
    }
}

extension FileMenuItem.Action {
    var symbol: String {
        switch self {
        case .copy: "doc.on.doc"
        case .share: "square.and.arrow.up"
        case .showInFinder: "macwindow"
        case .showInFolder: "folder"
        case .open: "photo"
        case .openElsewhere: "arrow.up.forward.app"
        case .makePrivate: "eye.slash"
        case .endPrivate: "eye"
        case .favorite: "heart"
        case .unfavorite: "heart.slash"
        case .makeSet: PlaceRow.symbolOfSet
        case .makeSetsInside: "rectangle.portrait.on.rectangle.portrait.angled"
        case .endSet, .endSetsInside: "folder"
        }
    }
}

struct RemoveLibrary: View {
    let model: AppModel

    var body: some View {
        if let library = model.libraries.first(where: \.isOpen) {
            Button("從清單移除「\(library.name)」", systemImage: "minus.circle") { model.remove(library.id) }
                .disabled(!model.state(of: .libraryMenu).isEnabled)
                .help("只從清單移除，照片庫的檔案都不會更動")
        }
    }
}

/// Every command: the menus of a Mac, and what an iPad lists while ⌘ is held.
struct MenuBar: Commands {
    let model: AppModel
    let picker: FolderPicker

    var body: some Commands {
        CommandGroup(replacing: .appSettings) { item(.settings) }
        CommandGroup(replacing: .newItem) {
            item(.addTag)
            item(.addCategory)
            Divider()
            CommandButton(model: model, command: .addLibrary, hasKey: true) { picker.open(to: .add) }
            LibrariesInMenuBar(model: model)
            Divider()
            Menu("範本") { TemplateLines(model: model, picker: picker) }
        }
        CommandGroup(after: .pasteboard) {
            // `拷貝` and `全選` stand above, with the system's own lines (`EditActions`).
            CommandButton(model: model, command: .selectNone, hasKey: true) {
                if !InputMethod.isInAField { model.perform(.selectNone) }
            }
            #if os(iOS)
                item(.select)
            #endif
            Divider()
            item(.search)
        }
        SidebarCommands()
        CommandGroup(after: .sidebar) {
            Divider()
            item(.refresh)
            Divider()
            SortMenuInMenuBar(model: model)
            item(.includeSubfolders)
            item(.square)
            item(.playsAnimated)
            item(.hideRestricted)
            item(.filter)
            Divider()
            item(.larger)
            item(.smaller)
            item(.actualSize)
            Divider()
            item(.details)
            #if os(macOS)
                item(.row)
            #endif
            item(.playPause)
            item(.skipBack)
            item(.skipForward)
            item(.loop)
            Divider()
        }
        CommandMenu("前往") {
            item(.back)
            Divider()
            item(.openPhoto)
            item(.previous)
            item(.next)
            Divider()
            item(.showAllPhotos)
            item(.showUnfiled)
            item(.showAllTags)
            item(.showUntagged)
        }
        CommandMenu("照片") {
            CommandButton(model: model, command: .share) { model.share(from: nil) }
            // The key itself is taken before the menu gets it, since the system goes on pressing it for as long as a person holds
            // it: on a Mac by `takesHeart`, on an iPad by `UIKeyCommand(heart:)`.
            item(.favorite)
            Divider()
            item(.makePrivate)
            Divider()
            item(.rate1)
            item(.rate2)
            item(.rate3)
            item(.rate4)
            item(.rate5)
            item(.rate0)
            Divider()
            item(.fewerStars)
            item(.moreStars)
        }
    }

    private func item(_ command: Command) -> some View {
        CommandButton(model: model, command: command, hasKey: true)
    }
}

private struct LibrariesInMenuBar: View {
    let model: AppModel

    var body: some View {
        let state = model.state(of: .libraryMenu)
        Menu(content: { Libraries(model: model) }, label: { Text(verbatim: state.title) })
            .disabled(!state.isEnabled || model.libraries.isEmpty)
            .help(Text(verbatim: state.help))
        RemoveLibrary(model: model)
    }
}

private struct SortMenuInMenuBar: View {
    let model: AppModel

    var body: some View {
        let state = model.state(of: .sortMenu)
        Menu {
            SortChoices(model: model)
            // As one group under its name, below what is about the photos (BROWSE-37.5).
            Section("資料夾") { FolderSortChoices(model: model) }
        } label: {
            Text(verbatim: state.title)
        }
        .disabled(!state.isEnabled)
        .help(Text(verbatim: state.help))
    }
}
