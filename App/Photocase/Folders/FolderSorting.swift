import PhotocaseAppModel
import SwiftUI

/// The orders of the folders and their directions, the same in each place that has them (BROWSE-71.1).
struct FolderSortChoices: View {
    let model: AppModel

    var body: some View {
        let menu = model.folderSortMenu
        Group {
            Picker(
                "排序方式",
                selection: Binding {
                    menu.order.key
                } set: {
                    model.sortFolders(by: $0)
                }
            ) {
                ForEach(menu.keys, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
            }
            Picker(
                "順序",
                selection: Binding {
                    menu.order.ascending
                } set: {
                    model.sortFolders(ascending: $0)
                }
            ) {
                ForEach(menu.directions, id: \.value) { Text(verbatim: $0.title).tag($0.value) }
            }
        }
        .pickerStyle(.inline)
        .disabled(!model.state(of: .folderSortMenu).isEnabled)
    }
}

/// The menu at the title above the photos, which is only its icon (BROWSE-37.5).
struct FolderSortButton: View {
    let model: AppModel

    var body: some View {
        let state = model.state(of: .folderSortMenu)
        Menu {
            FolderSortChoices(model: model)
        } label: {
            Label {
                Text(verbatim: state.title)
            } icon: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .labelStyle(.iconOnly)
            .font(.body)
            // With larger letters it would be wider than its button, and go over the edge of the grid.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            // As large as a finger needs it.
            .frame(width: Self.side, height: Self.side)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .foregroundStyle(.tint)
        .disabled(!state.isEnabled)
        .help(Text(verbatim: state.help))
    }

    #if os(macOS)
        static let side = 24.0
    #else
        static let side = 44.0
    #endif
}

extension View {
    /// The name of the section `資料夾`, with the menu `排序資料夾` by a right click or a long press.
    func sortsFolders(_ model: AppModel, where isOfFolders: Bool) -> some View {
        contentShape(.rect).contextMenu {
            if isOfFolders { Section(model.state(of: .folderSortMenu).title) { FolderSortChoices(model: model) } }
        }
    }
}

#if os(iOS)
    /// The name of the section `資料夾` in the iPad's sidebar. A press folds the section, and a long press has the menu
    /// `排序資料夾`: on the name of a section that folds, the system takes a long press for a press and opens no context menu.
    struct FoldersName: View {
        let model: AppModel
        let section: SidebarSection

        var body: some View {
            Menu {
                FolderSortChoices(model: model)
            } label: {
                Text(verbatim: section.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            } primaryAction: {
                model.fold(section.kind, !section.isFolded)
            }
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
        }
    }
#endif

extension PlaceRow {
    /// Whether it has the same number and the same newest photo as another one of the same place.
    func says(theSameAs other: PlaceRow) -> Bool { count == other.count && cover?.photo == other.cover?.photo }
}
