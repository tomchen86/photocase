import PhotocaseAppModel
import SwiftUI
import UniformTypeIdentifiers

@main
struct PhotocaseApp: App {
    @State private var model = AppModel(.ofThisDevice)
    @State private var picker = FolderPicker()
    #if os(macOS)
        @NSApplicationDelegateAdaptor private var quitting: Quitting
    #else
        @UIApplicationDelegateAdaptor private var edit: EditActions
    #endif

    #if os(iOS)
        init() {
            // The system's own "Find" and "Find and Replace" have the keys of the search field and of the filter button.
            let menus = UIMainMenuSystem.Configuration()
            menus.findingPreference = .removed
            UIMainMenuSystem.shared.setBuildConfiguration(menus)
        }
    #endif

    var body: some Scene {
        #if os(macOS)
            Window("Photocase", id: "main") { window }
                .defaultSize(width: 1180, height: 760)
                .commands { MenuBar(model: model, picker: picker) }
        #else
            // One window: Info.plist says that the app has no second scene.
            WindowGroup { window }
                .commands { MenuBar(model: model, picker: picker) }
        #endif
    }

    private var window: some View {
        MainView(model: model, picker: picker)
            #if os(macOS)
                .onAppear { quitting.model = model }
            #else
                .onAppear { edit.model = model }
            #endif
    }
}

/// The system's picker for folders and files. The menu bar and the window both open it.
@MainActor @Observable
final class FolderPicker {
    enum Purpose {
        case add
        case locate(LibraryEntry.ID)
        case importTemplate
    }

    var isOpen = false
    /// It stays after the picker has closed, which can be before its answer comes.
    private(set) var purpose = Purpose.add

    var types: [UTType] {
        if case .importTemplate = purpose { [.json] } else { [.folder] }
    }

    func open(to purpose: Purpose) {
        (self.purpose, isOpen) = (purpose, true)
    }
}

extension Surroundings {
    @MainActor fileprivate static var ofThisDevice: Surroundings {
        #if os(macOS)
            let (device, name) = (Device.mac, Host.current().localizedName ?? "Mac")
        #else
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let (device, name) = (isPad ? Device.iPad : .iPhone, UIDevice.current.name)
        #endif
        // Named after the app's identifier, since on a Mac every app has this folder in common.
        let ownFolder = URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "photocase", directoryHint: .isDirectory)
        return Surroundings(device: device, deviceName: name, ownFolder: ownFolder, folderAccess: FolderRights())
    }
}
