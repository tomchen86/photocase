import Foundation
import PhotocaseCore

/// The settings of a library while a person changes them.
struct SettingsEditing: Sendable {
    let id = UUID()
    /// The rules that the library had when the screen was opened. Only what differs from them is saved.
    var opened: OrganizingRules
    var entered: OrganizingRules
    /// Which of the restricted names are one tag.
    private let names: [RestrictedTag]
    private let listed: TagSet
    /// Why the last save was not finished.
    var problem: Problem?
    /// Whether a refresh ended after that save, before which nobody knows what it did.
    var isRefreshed = false
    /// What is saved once a refresh has succeeded.
    var savedAfterRefresh: OrganizingRules?
    /// What saves that failed tried to save. Nobody knows how much of it is in the files.
    var tried: [OrganizingRules] = []

    init(of library: Library) throws {
        opened = library.rules
        entered = library.rules
        names = try library.restrictedTagNames()
        listed = TagSet(library.tagList.categories + library.tagList.tags)
    }

    var addedTags: [TagPath] { entered.restrictedTags.without(opened.restrictedTags) }
    var removedTags: [TagPath] {
        ([opened] + tried).flatMap(\.restrictedTags).distinct.without(entered.restrictedTags)
    }

    /// Every name of the tag that one names.
    private func allNames(of tag: TagPath) -> [TagPath] {
        let entry = names.first { $0.tag.key == tag.key }
        return entry.map { [$0.tag] + $0.oldNames } ?? [tag]
    }

    mutating func restrict(_ tag: TagPath) {
        entered.restrictedTags += allNames(of: tag).without(entered.restrictedTags)
    }

    mutating func takeOff(_ tag: TagPath) {
        entered.restrictedTags = entered.restrictedTags.without(allNames(of: tag))
    }

    /// One line for each tag that is restricted with what is entered.
    var rows: [RestrictedTagRow] {
        let entered = TagSet(entered.restrictedTags)
        let known = names.filter { ([$0.tag] + $0.oldNames).contains(where: entered.contains) }
        let others = self.entered.restrictedTags.distinct.without(known.flatMap { [$0.tag] + $0.oldNames })
        return (known + others.map { RestrictedTag(tag: $0, isInTagList: listed.contains($0)) }).map { entry in
            let title = entry.tag.title
            var details: [String] = []
            if !entry.oldNames.isEmpty {
                details.append(text("以前叫做 \(entry.oldNames.map(\.title).joined(separator: "、"))"))
            }
            if !entry.isInTagList { details.append(text("已不在標籤清單裡")) }
            return RestrictedTagRow(
                tag: entry.tag, title: title, detail: details.isEmpty ? nil : details.joined(separator: "；"),
                help: text("不再把「\(title)」當作私密標籤"))
        }
    }
}

extension PlaceRow {
    /// The settings name restricted tags, and show no photo that has one (BROWSE-28.1).
    fileprivate var withoutCovers: PlaceRow {
        var row = self
        (row.cover, row.inside) = (nil, inside.map(\.withoutCovers))
        return row
    }
}

extension SettingsScreen {
    /// - Parameter everything: All photos of the library, also hidden ones, which only the settings count.
    /// - Parameter restricted: What restricts photos now: another device can have changed that since the settings opened.
    init(_ editing: SettingsEditing, everything: ShownPhotos?, restricted: [TagPath], isSaving: Bool) {
        let after = restricted.without(editing.removedTags) + editing.addedTags
        let count = editing.removedTags.isEmpty ? 0 : everything?.count(restrictedBy: restricted, andNotBy: after) ?? 0
        let isWaiting = editing.problem != nil && !editing.isRefreshed
        self.init(
            rules: editing.entered, folderRules: Self.folderRules, help: Self.help, restrictedTags: editing.rows,
            tagsToRestrict: everything?.allTags.map(\.withoutCovers) ?? [],
            photosToShow: count == 0 ? nil : text("儲存後會顯示 \(numberOfPhotos(count))目前算是私密的照片。"),
            canEnter: !isSaving, canSave: !isSaving && !isWaiting && editing.savedAfterRefresh == nil)
    }

    private static var folderRules: [SortMenu.Choice<String>] {
        [
            SortMenu.Choice("{yyyy}/{yyyy}-{mm} {event}", title: text("年／年-月 事件（預設）")),
            SortMenu.Choice("{yyyy}/{yyyy}-{mm}/{event}", title: text("年／年-月／事件（三層）")),
            SortMenu.Choice("{yyyy}/{yyyy}-{mm}-{dd} {event}", title: text("年／年-月-日 事件")),
            SortMenu.Choice("{place}/{yyyy}-{mm} {event}", title: text("地點／年-月 事件")),
            SortMenu.Choice("{yyyy}/{event}", title: text("年／事件")),
            SortMenu.Choice("收藏/{類型}/{作者}", title: text("收藏／類型／作者（插畫收藏）")),
        ]
    }

    private static var help: Help {
        Help(
            folderRule: text(
                "{yyyy} 年、{mm} 月、{dd} 日、{event} 事件、{place} 地點。也可以用分類的名稱，例如 {類型}、{作者}、{作品}，會換成照片在那個分類裡的標籤。"
            ),
            screenshotsFolderRule: text("留空就不分開"),
            filenameRule: text("{date} 拍攝日期、{keywords} 關鍵字、{original} 原檔名"))
    }
}
