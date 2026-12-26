import Foundation
import PhotocaseCore

// What the app says before a template is applied (TEMPLATES-5.1, TEMPLATES-6.1).

extension TagScene {
    /// Always asks first. The question is the same for both uses.
    func answer(_ applied: TemplateToApply, _ use: TemplateUse?, agreedTo agreed: Question?) -> TagAnswer {
        let template = applied.template
        let new: TagList
        do {
            new = try self.applied(.apply(applied, use))
        } catch TagListError.nameTaken(let here) {
            return .refused(words(ofTaken: here), naming: isHidden(here.path) ? [] : [here.path])
        } catch {
            return .refused(text("「\(template.name)」範本不能加進這個照片庫。"), naming: [])
        }
        let texts =
            hides
            ? [
                text("會加入範本裡有、這個照片庫還沒有的分類和標籤。照片都不會更動。"),
                text("範本的整理規則，要先關掉「隱藏私密照片」才能套用。"),
            ] : [words(ofAdded: new)] + words(ofRules: template.rules)
        let question = Question(
            title: text("套用「\(template.name)」範本？"), text: texts.joined(separator: "\n"), agree: "")
        guard let use, question == agreed else { return .asks(question, naming: []) }
        let restricts = use == .everything ? template.rules.restrictedTags : []
        return .goes(new, restricted: restrictedTags + restricts)
    }

    private func words(ofTaken here: TagListItem) -> String {
        if isHidden(here.path) {
            return text("範本裡有一個分類或標籤，和這個照片庫裡私密的那一個同名，但一個是分類，一個是標籤，所以不能套用。請先關掉「隱藏私密照片」，再套用一次。")
        }
        return here.kind == .tag
            ? text("「\(here.path.title)」在這個照片庫是標籤，在範本裡是分類。分類和標籤不能在同一層同名，請先把這裡的改名，再套用範本。")
            : text("「\(here.path.title)」在這個照片庫是分類，在範本裡是標籤。分類和標籤不能在同一層同名，請先把這裡的改名，再套用範本。")
    }

    private func words(ofAdded new: TagList) -> String {
        let categories = new.categories.count - tagList.categories.count
        let tags = new.tags.count - tagList.tags.count
        let what = [
            categories > 0 ? text("\(categories) 個分類") : nil, tags > 0 ? text("\(tags) 個標籤") : nil,
        ].compactMap(\.self).joined(separator: text("和"))
        return (what.isEmpty ? text("範本裡的分類和標籤，這個照片庫都有了。") : text("會加入 \(what)，已經有的不會重複。"))
            + text("照片都不會更動。")
    }

    /// What each rule is now and would be, and what that does to private photos.
    private func words(ofRules new: OrganizingRules) -> [String] {
        var now = rules
        // Also what a refresh has found since the rules were read.
        now.restrictedTags = restrictedTags
        let differences = now.differences(from: new)
        guard !differences.isEmpty else { return [text("整理規則已經和範本的一樣。")] }
        var texts = [text("選「都套用」的話，下面的整理規則也會換成範本的：")]
        texts += differences.map { rule in
            switch rule {
            case .folder: Self.line(text("資料夾規則"), now.folderRule.short, new.folderRule.short)
            case .screenshotsFolder:
                Self.line(
                    text("截圖與文件放在"), now.screenshotsFolderRule.short, new.screenshotsFolderRule.short)
            case .renaming: Self.line(text("整理時改檔名"), Self.words(now.renaming), Self.words(new.renaming))
            case .filename: Self.line(text("檔名"), now.filenameRule.short, new.filenameRule.short)
            case .restrictedTags:
                Self.line(text("私密標籤"), now.restrictedTags.listed(), new.restrictedTags.listed())
            case .agentInstructions:
                text("・給 AI 的說明，AI 會照著做，請先看過。現在是：") + "\n" + Self.orNone(now.agentInstructions) + "\n"
                    + text("會換成：") + "\n" + Self.orNone(new.agentInstructions)
            }
        }
        let (opened, closed) = countPhotos(
            that: .apply(TemplateToApply(template: Template(name: "", tagList: TagList(), rules: new)), .everything),
            TagSet(new.restrictedTags))
        if opened > 0 { texts.append(text("\(numberOfPhotos(opened))照片不再是私密照片，之後會顯示出來。")) }
        if closed > 0 { texts.append(text("\(numberOfPhotos(closed))照片會變成私密照片。")) }
        return texts
    }

    private static func line(_ rule: String, _ now: String, _ new: String) -> String {
        text("・\(rule)：\(orNone(now)) → \(orNone(new))")
    }

    private static func words(_ isOn: Bool) -> String { isOn ? text("要") : text("不要") }

    private static func orNone(_ rule: String) -> String { rule.isEmpty ? text("（沒有）") : rule }
}

extension Template {
    /// The names in it that are private, be it by its own rules or by `others`: its categories and tags, and the
    /// restricted tags of its rules, which keep the names that a private tag had (LIBRARY-24.1).
    func privateNames(restrictedBy others: [TagPath]) -> [TagPath] {
        let restricted = TagSet(rules.restrictedTags + others)
        return (tagList.categories + tagList.tags + rules.restrictedTags).filter(restricted.covers).distinct
    }
}

extension [TagPath] {
    /// As many of them as a person would read, one after another.
    func listed() -> String {
        let names = prefix(100).map(\.title.short).joined(separator: text("、"))
        return count > 100 ? text("\(names)等 \(count) 個") : names
    }
}

extension String {
    /// In one line, and not more than fits a few of the screen: a file from elsewhere can have a name as long as a book, or
    /// one letter with as many accents, or one that looks like the next line of what the app says.
    var short: String {
        let scalars = unicodeScalars
        guard let end = scalars.index(startIndex, offsetBy: 200, limitedBy: endIndex), end < endIndex else {
            return inOneLine
        }
        return String(scalars[..<end]).inOneLine + "…"
    }
}
