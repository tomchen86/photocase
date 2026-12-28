import Foundation
import PhotocaseCore

/// What the app does with a change of the categories and tags that a person asks for.
enum TagAnswer: Sendable {
    /// Nothing, with the reason, and the categories and tags that it names.
    case refused(String, naming: [TagPath])
    /// It asks first.
    case asks(Question, naming: [TagPath])
    /// It saves this tag list, after which these tags are restricted.
    case goes(TagList, restricted: [TagPath])
}

/// The categories, tags, and photos of one moment, from which the app tells what a change would do (TAGMANAGER-4.1 to
/// TAGMANAGER-9.1), or a template (`TemplateScene.swift`). Only what is shown is named and counted.
struct TagScene: Sendable {
    /// Also what is hidden.
    private let all: ShownPhotos
    private let shown: ShownPhotos
    let tagList: TagList
    let rules: OrganizingRules
    let restrictedTags: [TagPath]
    private let restricted: TagSet
    let hides: Bool

    /// Nil where nothing may be shown.
    init?(_ photos: PhotosToShow, rules: OrganizingRules, hides: Bool) {
        guard let shown = hides ? photos.whileHiding : photos.whileShowing else { return nil }
        (all, self.shown, self.rules, self.hides) = (photos.whileShowing, shown, rules, hides)
        (tagList, restrictedTags) = (photos.tagList, photos.restrictedTags)
        restricted = TagSet(restrictedTags)
    }

    func isHidden(_ tag: TagPath) -> Bool {
        hides && (restricted.covers(tag) || all.kind(of: tag) != nil && shown.kind(of: tag) == nil)
    }

    // MARK: - For a form

    /// The categories that something can go into, in the order of All Tags. For one that is moved, not the category that
    /// it is in directly, nor itself, nor those in it.
    func categories(for moved: TagPath? = nil) -> [TagPath] {
        shown.tagItems.filter { $0.kind == .category }.map(\.path).filter { category in
            guard let moved else { return true }
            return !category.isOrIsIn(moved) && category.key != moved.above?.key
        }
    }

    /// How many photos change with a category or a tag.
    func reach(of item: TagPath) -> String {
        let count = shown.count(of: item)
        let what = count == 0 ? text("目前沒有照片用到。") : text("有 \(numberOfPhotos(count))照片會跟著改。")
        return hides ? what + others : what
    }

    private var others: String { text("沒有顯示的照片也會一起改。") }

    // MARK: - What cannot be

    /// Why a change cannot be made like this, or nil.
    func refusal(of edit: TagEdit) -> (text: String, names: [TagPath])? {
        if case .several(let several) = edit { return refusal(of: several) }
        for tag in [edit.item, edit.destination].compactMap(\.self) where all.kind(of: tag) == nil {
            return (words(ofGone: tag), [tag])
        }
        if edit.isOfPhotos, let tag = [edit.item, edit.merged].compactMap(\.self).first(where: hidesSomething) {
            return (words(ofHiddenIn: tag), [tag])
        }
        return refusalOfTarget(of: edit)
    }

    /// The first of the tags for which it cannot be done.
    private func refusal(of several: SeveralTags) -> (text: String, names: [TagPath])? {
        for edit in several.edits {
            // One that is a category by now is not what the person selected.
            guard let tag = edit.item, all.kind(of: tag) == .tag else {
                return edit.item.map { (words(ofGone: $0), [$0]) }
            }
            if let category = edit.destination, all.kind(of: category) == nil {
                return (words(ofGone: category), [category])
            }
        }
        for item in all.tagItems where hides && shown.kind(of: item.path) == nil {
            if let tag = several.edit(of: item.path)?.item { return (words(ofHiddenIn: tag), [tag]) }
        }
        return several.edits.lazy.compactMap { edit in
            refusalOfTarget(of: edit).map { ($0.text, $0.names + [edit.item].compactMap(\.self)) }
        }.first
    }

    private func words(ofGone tag: TagPath) -> String {
        text("「\(tag.shownName)」已經不在標籤清單裡，可能在別的裝置上改了名稱，或是刪除了。")
    }

    private func words(ofHiddenIn tag: TagPath) -> String {
        text("「\(tag.shownName)」裡有現在沒有顯示的東西。請先關掉「隱藏私密照片」，再改這個分類。")
    }

    /// Why nothing can have the name, or come to the place, that the change gives it.
    private func refusalOfTarget(of edit: TagEdit) -> (text: String, names: [TagPath])? {
        guard edit.merged == nil, let target = edit.target else { return nil }
        if target.name.unicodeScalars.contains("|") {
            return (text("名稱不能有「|」，它用來分開一層一層的分類。"), [])
        }
        guard target.key != edit.item?.key, let there = all.kind(of: target) else { return nil }
        if there != kind(of: edit) {
            // The person gave the name and the place.
            return (text("這裡已經有叫「\(target.shownName)」的\(there.title)。分類和標籤不能在同一層同名，請換一個名稱。"), [])
        }
        if isHidden(target) {
            return (text("已經有「\(target.title)」了，它是私密的，現在沒有列出來。關掉「隱藏私密照片」就看得到。"), [])
        }
        // One that only photos have can be put into the tag list.
        guard edit.item == nil, TagSet(tagList.categories + tagList.tags).contains(target) else { return nil }
        return (text("已經有「\(target.title)」了。"), [target])
    }

    private func kind(of edit: TagEdit) -> TagListItem.Kind? {
        if case .add(let kind, _, _) = edit { kind } else { edit.item.flatMap(all.kind) }
    }

    private func hidesSomething(in tag: TagPath) -> Bool {
        hides && all.tagItems.contains { shown.kind(of: $0.path) == nil && $0.path.isOrIsIn(tag) }
    }

    // MARK: - What is asked first

    /// - Parameter agreed: The question to which the person has agreed, or nil where there was none.
    func answer(_ edit: TagEdit, agreedTo agreed: Question? = nil) -> TagAnswer {
        if case .apply(let template, let use) = edit { return answer(template, use, agreedTo: agreed) }
        if let refusal = refusal(of: edit) { return .refused(refusal.text, naming: refusal.names) }
        let merging = merging(edit)
        if merging != edit { return answer(merging, agreedTo: agreed) }
        let new: TagList
        do {
            new = try applied(edit)
        } catch {
            return refused(edit, after: error)
        }
        let namesakes = namesakes(of: edit)
        let after = restrictedTags(after: edit)
        var texts = namesakes.isEmpty ? consequences(of: edit) : [words(namesakes)]
        texts += privacy(of: edit, after: TagSet(after))
        guard !texts.isEmpty else { return .goes(new, restricted: after) }
        if edit.isOfPhotos, hides { texts.append(others) }
        if edit.cannotBeTakenBack { texts.append(text("在 App 裡不能還原。")) }
        let (title, agree) = self.title(of: edit, hasNamesakes: !namesakes.isEmpty)
        let question = Question(title: title, text: texts.joined(separator: "\n"), agree: agree)
        if question == agreed { return .goes(new, restricted: after) }
        let names = edit.parts.flatMap { [$0.item, $0.destination] }.compactMap(\.self) + namesakes.map(\.path)
        return .asks(question, naming: names)
    }

    /// The same change, which merges what goes to where one of its name is.
    private func merging(_ edit: TagEdit) -> TagEdit {
        if case .several(let several) = edit { return .several(SeveralTags(several.edits.map(merging))) }
        guard let item = edit.item, edit.merged == nil, let target = edit.target, target.key != item.key,
            let there = all.listed(target)
        else { return edit }
        return .merge(item, into: there.path)
    }

    private func title(of edit: TagEdit, hasNamesakes: Bool) -> (title: String, agree: String) {
        let (name, target) = (edit.item?.shownName ?? "", edit.target)
        let isUsed = text("其他地方已經有「\(target?.shownName ?? "")」")
        switch edit {
        case .add: return (hasNamesakes ? isUsed : text("新增「\(target?.shownName ?? "")」？"), text("仍要新增"))
        case .rename:
            return (hasNamesakes ? isUsed : text("把「\(name)」改成「\(target?.shownName ?? "")」？"), text("仍要改名"))
        case .move(_, let category):
            return (
                category.map { text("把「\(name)」移到「\($0.title)」？") } ?? text("把「\(name)」移到最上層？"), text("移動")
            )
        case .merge(_, let into): return (text("把「\(name)」合併到「\(into.title)」？"), text("合併"))
        case .delete(let item):
            let isCategory = all.kind(of: item) == .category
            return (isCategory ? text("刪除分類「\(name)」？") : text("刪除標籤「\(name)」？"), text("刪除"))
        case .several(let several):
            let count = several.edits.count
            guard let target = several.edits.first?.target else { return (text("刪除 \(count) 個標籤？"), text("刪除")) }
            return (
                target.above.map { text("把 \(count) 個標籤移到「\($0.title)」？") } ?? text("把 \(count) 個標籤移到最上層？"),
                text("移動")
            )
        case .pin, .unpin, .movePin, .style, .apply: return ("", "")
        }
    }

    /// What is told of every change of this kind (TAGMANAGER-7.1).
    private func consequences(of edit: TagEdit) -> [String] {
        switch edit {
        case .merge(let item, let into):
            let count = shown.count(of: item)
            let isCategory = all.kind(of: item) == .category
            return [
                count == 0
                    ? text("目前沒有照片用到「\(item.title)」。")
                    : text("有 \(numberOfPhotos(count))照片的「\(item.title)」會改成「\(into.title)」。"),
                isCategory ? text("裡面的標籤和子分類會放進「\(into.title)」。") : nil,
                text("「\(item.title)」會從清單拿掉。"),
            ].compactMap(\.self)
        case .delete(let item): return consequences(ofDeleting: [item])
        case .several(let several):
            guard several.edits.first?.target != nil else {
                let tags = several.edits.compactMap(\.item)
                let names = tags.map { text("「\($0.shownName)」") }.sixAtMost()
                return [text("會刪除\(names)。")] + consequences(ofDeleting: tags)
            }
            return consequences(ofMerging: several.edits.filter { $0.merged != nil })
        case .add, .rename, .move, .pin, .unpin, .movePin, .style, .apply: return []
        }
    }

    private func consequences(ofDeleting items: [TagPath]) -> [String] {
        let deleted = TagSet(items)
        let inside = shown.tagItems.filter { deleted.holds($0.path) }
        let (tags, categories) = (inside.count { $0.kind == .tag }, inside.count { $0.kind == .category })
        let what = [
            tags > 0 ? text("\(tags) 個標籤") : nil, categories > 0 ? text("\(categories) 個子分類") : nil,
        ].compactMap(\.self).joined(separator: text("和"))
        let count = shown.count(ofAny: items)
        return [
            inside.isEmpty ? nil : text("裡面的 \(what)也會一起刪除。"),
            (count == 0 ? text("目前沒有照片用到。") : text("會從 \(numberOfPhotos(count))照片上拿掉。"))
                + text("照片本身不會被刪除。"),
        ].compactMap(\.self)
    }

    /// Of several tags, those that are merged. The others only get another place.
    private func consequences(ofMerging edits: [TagEdit]) -> [String] {
        if edits.count < 2 { return edits.flatMap(consequences) }
        let paths = edits.compactMap { edit in
            edit.item.flatMap { item in edit.target.map { text("・\(item.title) → \($0.title)") } }
        }
        let count = shown.count(ofAny: edits.compactMap(\.item))
        return [text("這些標籤那裡已經有了，會合併成一個，原本的會從清單拿掉：")] + paths.prefix(6)
            + (paths.count > 6 ? [text("還有 \(paths.count - 6) 個")] : [])
            + [count == 0 ? text("目前沒有照片用到。") : text("有 \(numberOfPhotos(count))照片會跟著改。")]
    }

    // MARK: Names that are used already

    /// Where else the new name is, among what is listed (TAGMANAGER-5.1).
    private func namesakes(of edit: TagEdit) -> [TagListItem] {
        guard let target = edit.target else { return [] }
        switch edit {
        case .rename(let item, _) where item.key.last != target.key.last: break
        case .add: break
        default: return []
        }
        return shown.namesakes(of: target)
    }

    private func words(_ namesakes: [TagListItem]) -> String {
        var lines = namesakes.prefix(6).map { item in
            text("・\(item.path.title)（\(item.kind.title)，\(numberOfPhotos(shown.count(of: item.path)))）")
        }
        if namesakes.count > 6 { lines.append(text("還有 \(namesakes.count - 6) 個")) }
        lines.append(text("Finder 和其他 App 只看得到名稱，會把它們當成同一個標籤。"))
        return lines.joined(separator: "\n")
    }

    // MARK: Private photos

    /// What the core restricts after a change (LIBRARY-17.3, LIBRARY-24.1). The old names stay restricted.
    private func restrictedTags(after edit: TagEdit) -> [TagPath] {
        let moved = edit.parts.flatMap { edit -> [TagPath] in
            guard edit.isOfPhotos, let item = edit.item, let target = edit.target else { return [] }
            return restrictedTags.filter { $0.isOrIsIn(item) }.compactMap(edit.follow)
                + (restricted.covers(item) ? [target] : [])
        }
        return moved.isEmpty ? restrictedTags : (restrictedTags + moved).distinct
    }

    /// What a change does to private photos, categories, and tags (TAGMANAGER-8.1).
    private func privacy(of edit: TagEdit, after: TagSet) -> [String] {
        var texts: [String] = []
        let wasRestricted = edit.item.map(restricted.covers) ?? false
        let isPrivateName = edit.merged == nil && !wasRestricted && edit.target.map(restricted.contains) == true
        if isPrivateName, let target = edit.target {
            texts.append(
                text("「\(target.title)」是私密的名稱，有它的照片都是私密照片。")
                    + (hides ? text("所以「隱藏私密照片」打開時，它不會列出來。") : ""))
        }
        guard edit.isOfPhotos else { return texts }

        let (opened, closed) = countPhotos(that: edit, after)
        if opened > 0 { texts.append(text("\(numberOfPhotos(opened))照片不再是私密照片，之後會顯示出來。")) }
        if closed > 0 { texts.append(text("\(numberOfPhotos(closed))照片會變成私密照片。")) }

        let closedTags = shown.tagItems.map(\.path).filter { tag in
            !restricted.covers(tag) && !edit.merges(tag)
        }.compactMap(edit.follow).filter(after.covers)
        let known = TagSet(closedTags + (isPrivateName ? [edit.target].compactMap(\.self) : []))
        // Not those in one that is named already.
        let named = closedTags.filter { !known.holds($0) && !(isPrivateName && $0.key == edit.target?.key) }
        if !named.isEmpty {
            let names = named.map { text("「\($0.title)」") }.sixAtMost()
            texts.append(named.count > 6 ? text("這些標籤會變成私密的：\(names)。") : text("\(names)會變成私密的。"))
        }
        let stay = edit.parts.compactMap { edit in
            if case .move(let item, _) = edit, restricted.holds(item) { edit.target } else { nil }
        }.filter { !restricted.covers($0) }.map { text("「\($0.title)」") }
        if !stay.isEmpty {
            texts.append(
                stay.count == 1
                    ? text("\(stay[0])仍然是私密的。要讓它不再私密，請到「設定」把它從私密標籤拿掉。")
                    : text("這些標籤仍然是私密的：\(stay.sixAtMost())。要讓它們不再私密，請到「設定」把它們從私密標籤拿掉。"))
        }
        return texts
    }

    /// How many shown photos have no restricted tag any more after a change, nor look like a photo with one, and how many do
    /// then.
    func countPhotos(that edit: TagEdit, _ after: TagSet) -> (opened: Int, closed: Int) {
        // Most tags come many times.
        var known: [TagPath: (was: Bool, isNow: Bool)] = [:]
        func look(at tag: TagPath) -> (was: Bool, isNow: Bool) {
            if let found = known[tag] { return found }
            let found = (restricted.covers(tag), edit.follow(tag).map(after.covers) ?? false)
            known[tag] = found
            return found
        }
        var (opened, closed) = (0, 0)
        for item in shown.items where item.record != .unreadable {
            var (was, isNow) = (false, false)
            let looks = item.record.values.isNotRestricted ? [] : item.lookAlikes.flatMap(\.tags)
            for tag in item.record.values.tags + item.otherTags + looks {
                let found = look(at: tag)
                (was, isNow) = (was || found.was, isNow || found.isNow)
            }
            if was, !isNow { opened += 1 }
            if !was, isNow { closed += 1 }
        }
        return (opened, closed)
    }

    // MARK: - The change itself

    /// The tag list after a change. What only photos have, and what that is in, is put there first, so that it follows
    /// (TAGMANAGER-6.1).
    func applied(_ edit: TagEdit) throws -> TagList {
        var list = tagList
        let there = TagSet(list.categories + list.tags)
        let needed = edit.parts.flatMap { [$0.item, $0.destination] }.compactMap(\.self)
        let above = TagSet(needed.flatMap { tag in tag.names.indices.map { TagPath(names: Array(tag.names[...$0])) } })
        let whole = TagSet(
            edit.parts.filter(\.isOfPhotos).flatMap { [$0.item, $0.merged] }.compactMap(\.self))
        for item in all.tagItems where !there.contains(item.path) {
            // Where the tag list has a tag of which photos have it as a category, nothing can be put into that.
            if above.contains(item.path) || whole.covers(item.path) { _ = try? list.add(item) }
        }
        for edit in edit.parts { try change(&list, by: edit) }
        return list
    }

    private func change(_ list: inout TagList, by edit: TagEdit) throws {
        switch edit {
        case .add(let kind, let name, let category):
            try list.add(TagListItem(kind, TagPath(names: (category?.names ?? []) + [name])))
        case .rename(let item, let name): try list.rename(item, to: name)
        case .move(let item, let category): try list.move(item, to: category)
        case .merge(let item, let into): try list.merge(item, into: into)
        case .delete(let item): try list.delete(item)
        // Without pins of its own, the list would pin a category that was only on photos too.
        case .pin(let item): try list.setPins(tagList.pins.without([item]) + [item])
        case .unpin(let item): try list.setPins(list.pins.without([item]))
        case .movePin(let item, let next): try list.setPins(pins(of: list, moving: item, before: next))
        case .style(let category, let color, let icon):
            let old = list.style(of: category)
            try list.setStyle(CategoryStyle(color: color ?? old.color, icon: icon ?? old.icon), of: category)
        case .apply(let applied, _): try list.addMissing(from: applied.template.tagList)
        // Each of its parts comes by itself.
        case .several: break
        }
    }

    /// The pins in another order. One that is hidden stays after the pin that it came after (TAGMANAGER-15.1).
    private func pins(of list: TagList, moving pin: TagPath, before next: TagPath?) -> [TagPath] {
        var groups: [[TagPath]] = [[]]
        for pin in list.pins {
            if isHidden(pin) { groups[groups.count - 1].append(pin) } else { groups.append([pin]) }
        }
        func place(of pin: TagPath?) -> Int? { groups.firstIndex { $0.first?.key == pin?.key && pin != nil } }
        guard pin.key != next?.key, let old = place(of: pin) else { return list.pins }
        let moved = groups.remove(at: old)
        groups.insert(moved, at: place(of: next) ?? groups.count)
        return Array(groups.joined())
    }

    private func refused(_ edit: TagEdit, after error: any Error) -> TagAnswer {
        if case .several(let several) = edit {
            return .refused(text("這些標籤不能這樣改。"), naming: several.edits.compactMap(\.item))
        }
        guard case .merge(let item, let into) = edit, case TagListError.nameTaken(let by) = error else {
            let name = (edit.item ?? edit.target)?.shownName ?? ""
            return .refused(text("「\(name)」不能這樣改。"), naming: [edit.item].compactMap(\.self))
        }
        return .refused(
            text(
                "「\(item.title)」和「\(into.title)」裡都有「\(by.path.shownName)」，一個是標籤，一個是分類。分類和標籤不能在同一層同名，請先把其中一個改名，再合併。"
            ), naming: [item, into, by.path])
    }
}

extension TagEdit {
    /// What the item is merged into, or nil for every other change.
    fileprivate var merged: TagPath? {
        if case .merge(_, let into) = self { into } else { nil }
    }

    /// Whether a category or a tag goes into another one that is there.
    fileprivate func merges(_ tag: TagPath) -> Bool {
        if case .several(let several) = self { return several.edit(of: tag)?.merged != nil }
        return merged != nil && item.map(tag.isOrIsIn) == true
    }

    fileprivate var cannotBeTakenBack: Bool {
        switch self {
        case .merge, .delete: true
        case .several(let several): several.edits.contains(where: \.cannotBeTakenBack)
        case .add, .rename, .move, .pin, .unpin, .movePin, .style, .apply: false
        }
    }
}

extension TagList {
    fileprivate mutating func add(_ item: TagListItem) throws {
        switch item.kind {
        case .category: try addCategory(item.path.name, in: item.path.above)
        case .tag: try addTag(item.path.name, in: item.path.above)
        }
    }
}
