import Foundation

// What the user reads where the core refuses something (ORGANIZE-30.1).

extension LibraryError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unreadable(let file): "「\(file)」讀不出來，內容可能壞了"
        case .notDownloaded(let file, _): "「\(file)」還在雲端硬碟，沒有下載到這台裝置，現在也抓不下來"
        case .concurrentChange(let file): "「\(file)」剛好被另一個程式改了，請再試一次"
        case .missing(let file): "「\(file)」不見了。圖庫可能被搬走，或雲端硬碟還沒把它列出來"
        case .foundNoPhotos: "圖庫裡找不到任何照片，但上次還有。雲端硬碟可能還沒把檔案列出來"
        case .alreadyALibrary: "這個資料夾已經是一個圖庫"
        case .invalidTemplateName(let name): "「\(name)」不能當範本的名稱：名稱不能是空的，不能用「.」開頭，也不能有「/」"
        case .noTemplate(let name): "沒有叫「\(name)」的範本"
        case .templateNameTaken(let name): "已經有叫「\(name)」的範本"
        }
    }
}

extension RecordsError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidDeviceName(let name): "「\(name)」不能當裝置的名稱：名稱不能是空的"
        case .noDevice: "開啟圖庫時沒有說是哪一台裝置，所以不能記錄修改"
        case .notAPhoto(let photo): "圖庫裡沒有「\(photo.path)」這個檔案，或它不是照片"
        case .invalidRating(let rating): "評分只能是 0 到 5，不能是 \(rating)"
        case .invalidTag(let tag): "標籤「\(tag.text)」裡有一個名稱是空的"
        case .invalidFilename(let name): "「\(name)」不能當照片的檔名"
        case .noLoggedChange(let id): "沒有任何記錄檔記著「\(id)」這次修改"
        case .cannotBeASet(folder: ""): "圖庫自己的資料夾不能是套圖"
        case .cannotBeASet(let folder): "「\(folder)」不能是套圖：圖庫裡沒有這個資料夾，或裡面沒有照片"
        }
    }
}

extension TagListError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidName(let name): "「\(name)」不能當名稱：名稱不能是空的，也不能有「|」"
        case .notInTagList(let path): "標籤清單沒有「\(path.text)」"
        case .tagHoldsNothing(let tag): "「\(tag.text)」是一個標籤，裡面不能放東西"
        case .nameTaken(let item): "同一個地方已經有\(item.text)，分類和標籤不能同名"
        case .mergeInstead(nil, let existing): "同一個地方已經有「\(existing.text)」，不用再加一次"
        case .mergeInstead(let item?, let existing): "「\(item.text)」和「\(existing.text)」會變成同名，請改用合併"
        case .insideItself: "分類不能放進自己裡面，也不能和自己、和裡面或外面的分類合併"
        case .notATopLevelCategory(let path): "「\(path.text)」不是最上層的分類，所以沒有顏色和圖示"
        case .differentKinds: "標籤只能和標籤合併，分類只能和分類合併"
        case .holdsUnknown(let item): "要刪除的分類裡多了\(item.text)，是別的裝置剛加進去的"
        }
    }
}

extension TagListItem {
    fileprivate var text: String { (kind == .tag ? "標籤" : "分類") + "「\(path.text)」" }
}

extension LibraryPathError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nothingThere(let path): "圖庫裡沒有「\(path)」這個資料夾，也沒有這張照片"
        }
    }
}

/// What is wrong, and then what it is about, each in a line of its own. No name in it can add another line.
private func list(_ title: String, _ lines: [String]) -> String {
    ([title] + lines.map { "- " + $0.inOneLine }).joined(separator: "\n")
}

extension String {
    /// The text as a part of a line: without line breaks, and without the characters by which a name could erase that line in
    /// a terminal or show it in another order.
    public var inOneLine: String {
        unicodeScalars.split {
            $0.properties.isBidiControl
                || [.control, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory)
        }.map { String($0) }.joined(separator: " ")
    }
}

extension PlanError: LocalizedError {
    public var errorDescription: String? {
        list("計畫有 \(mistakes.count) 個地方不對，所以什麼都沒有動：", mistakes.map(\.text))
    }
}

extension PlanMistake {
    fileprivate var text: String {
        let place = [item.map { "第 \($0 + 1) 項" }, path.map { "「\($0)」" }, field.map { item == nil ? $0 : "的 \($0)" }]
            .compactMap(\.self)
        return (place.isEmpty ? "" : place.joined(separator: " ") + "：") + explanation
    }
}

extension OpeningUndoError: LocalizedError {
    public var errorDescription: String? {
        list("這次復原會拿掉這些照片的限制標籤，所以什麼都沒有動。使用者同意後，再加上 --restricted 執行一次：", photos.map { "「\($0.path)」" })
    }
}

extension AddingTagsError: LocalizedError {
    public var errorDescription: String? {
        list("這些標籤加不進去，所以一個都沒有加：", refused.map { "「\($0.tag.text)」：\($0.reason.localizedDescription)" })
    }
}

extension ConversionError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notAVideo(let video): "圖庫裡沒有「\(video.path)」這部影片"
        case .plays(let video): "「\(video.path)」本來就能播放，不用轉檔"
        case .damaged(let video): "「\(video.path)」壞了，讀不出來，所以不能轉檔"
        case .notDownloaded(let video): "「\(video.path)」還沒下載，或現在讀不到，所以不能轉檔"
        case .needsNewPicture(let video): "「\(video.path)」的畫面要重新壓縮才能播放，畫質會變差一點，所以要先說可以"
        case .noConverter: "這台裝置沒有轉檔用的程式"
        case .nameTaken(let file): "「\(file.path)」這個名稱已經有檔案或記錄在用，轉好的影片不能用；先把原檔改名再轉"
        case .changed(let video): "「\(video.path)」在轉檔的時候被搬走或改過，所以轉好的沒有放進圖庫"
        case .failed(let video): "「\(video.path)」轉檔失敗"
        case .stillDoesNotPlay(let video): "「\(video.path)」轉好以後還是不能播放，所以沒有放進圖庫"
        }
    }
}
