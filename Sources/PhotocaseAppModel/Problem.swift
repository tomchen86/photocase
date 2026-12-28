import Foundation
import PhotocaseCore

/// A text of the app in the person's language. The key is the text in Traditional Chinese (ADR-0013).
func text(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}

extension [String] {
    /// The first six of these names, and how many more there are.
    func sixAtMost() -> String {
        let names = prefix(6).joined(separator: text("、"))
        return count > 6 ? text("\(names)，還有 \(count - 6) 個") : names
    }
}

/// Why a library cannot be opened, refreshed, or saved.
enum Problem: Error {
    /// The system cannot find its folder, or does not let the app in.
    case folderNotFound
    /// The folder has neither settings nor a tag list.
    case noLibraryFiles
    /// The folder is on a network share and lists nothing, which can be over in a moment (ADR-0006).
    case listsNothing
    /// Nobody knows what a photo's record holds, so nothing is written over it (EDITING-9.1).
    case recordNotKnown
    case failed(any Error)

    init(_ error: any Error) {
        self = error as? Problem ?? .failed(error)
    }

    /// Whether another program held a file, which is mostly over in a moment.
    var isLock: Bool {
        if case .failed(let error) = self { (error as? CocoaError)?.code == .fileLocking } else { false }
    }

    /// Whether another program held a file, or changed one just then.
    var isOfAnotherProgram: Bool {
        if case .failed(LibraryError.concurrentChange) = self { true } else { isLock }
    }

    /// Whether the folder is there and does not list what it had, which on a network share can be over in a moment
    /// (ADR-0006).
    var isPartNotListed: Bool {
        switch self {
        case .noLibraryFiles, .listsNothing, .failed(LibraryError.missing), .failed(LibraryError.foundNoPhotos): true
        case .folderNotFound, .recordNotKnown, .failed: false
        }
    }

    /// What is wrong, in the words of a person.
    /// - Parameter folder: Where the library is, for errors that name a file by its whole path.
    /// - Parameter mayName: Whether the text may name a file, given by its path in the library.
    func words(library name: String, in folder: URL?, mayName: (String) -> Bool) -> String {
        switch self {
        case .folderNotFound:
            return text("找不到「\(name)」的資料夾，或是沒有權限打開它。它可能被移走或改名了，也可能是所在的磁碟沒有接上。")
        case .noLibraryFiles:
            return text("「\(name)」裡沒有照片庫自己的資料夾 _photocase。所在的磁碟或雲端硬碟可能還沒準備好，也可能是有人移走了它。")
        case .listsNothing:
            return text("還讀不到「\(name)」的內容，它在另一台電腦上。每 5 秒會再試一次。")
        case .recordNotKnown:
            return text("現在讀不到這張照片的標籤。等讀得到了，或是你同意建立新的記錄，才會存。")
        case .failed(let error):
            return Self.words(error, library: name) { path in
                let root = folder.map { $0.path + "/" } ?? ""
                let file = !root.isEmpty && path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
                return mayName(file) ? file : nil
            }
        }
    }

    /// - Parameter shown: The file as the text may name it, or nil.
    private static func words(_ error: any Error, library name: String, shown: (String) -> String?) -> String {
        /// The file, or what there is to say of one that cannot be named.
        func named(_ file: String) -> String {
            shown(file) ?? (Library.folder(ofTagFile: file) == nil ? text("一個檔案") : text("一個記錄標籤的檔案"))
        }
        switch error {
        case LibraryError.unreadable(let file):
            return text("「\(name)」的 \(named(file)) 讀不了：內容不完整，或是格式不對。")
        case LibraryError.notDownloaded(let file, _):
            return text("「\(name)」的 \(named(file)) 還沒下載。請連上網路後再試一次。")
        case LibraryError.missing(let file):
            return text("「\(name)」裡沒有 \(named(file))。所在的磁碟或雲端硬碟可能還沒準備好，也可能是有人移走了它。")
        case LibraryError.noTemplate(let template):
            return text("「\(name)」裡已經沒有「\(template)」範本，可能在別的裝置上改了名稱，或是刪除了。")
        case LibraryError.templateNameTaken(let template):
            return text("已經有「\(template)」範本，請換一個名稱。")
        case LibraryError.foundNoPhotos:
            return text("找不到「\(name)」的照片。所在的磁碟或雲端硬碟可能還沒準備好，也可能是有人移走了它們。")
        case LibraryError.concurrentChange(let file):
            return text("另一個程式正在更改「\(name)」的 \(named(file))。")
        case let error as CocoaError:
            let file = (error.filePath ?? error.url?.path).flatMap(shown) ?? ""
            switch error.code {
            case .fileLocking:
                return text("另一個程式正在使用「\(name)」的檔案，一直沒有放開。")
            case .fileWriteOutOfSpace:
                return text("「\(name)」所在的磁碟沒有空間了。")
            case .fileReadNoPermission, .fileWriteNoPermission, .fileWriteVolumeReadOnly:
                return file.isEmpty
                    ? text("沒有權限讀寫「\(name)」裡的檔案。") : text("沒有權限讀寫「\(name)」的 \(file)。")
            default:
                return file.isEmpty
                    ? text("「\(name)」裡有檔案讀不了，或是寫不進去。") : text("「\(name)」的 \(file) 讀不了，或是寫不進去。")
            }
        default:
            return text("「\(name)」裡有檔案讀不了，或是寫不進去。")
        }
    }

    /// The files that a refresh could not read (RECORDS-5.1).
    static func words(unreadable files: [String], library name: String, mayName: (String) -> Bool) -> String? {
        guard !files.isEmpty else { return nil }
        let named = files.filter(mayName)
        guard !named.isEmpty else { return text("「\(name)」裡有記錄標籤的檔案讀不了，那裡的照片先不顯示。") }
        return text("「\(name)」的這些檔案讀不了：\(named.joined(separator: "、"))")
    }
}
