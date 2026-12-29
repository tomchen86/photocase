/// What the tool can be asked to do (ORGANIZE-29.2).
enum Command: String, CaseIterable {
    case create, use, list, show, apply, undo, history
    case addTags = "add-tags"
    case markSets = "mark-sets"
    case unmarkSets = "unmark-sets"
    case refresh, videos, convert

    /// What follows the command, as the help shows it, and how many of it there can be.
    var parameters: (text: String, count: ClosedRange<Int>) {
        switch self {
        case .create, .use: ("<資料夾>", 1...1)
        case .list, .videos: ("[<路徑>]", 0...1)
        case .show: ("<路徑>", 1...1)
        case .apply: ("<計畫檔>", 1...1)
        case .undo: ("<代號>", 1...1)
        case .history, .refresh: ("", 0...0)
        case .addTags: ("<標籤>…", 1...Int.max)
        case .markSets, .unmarkSets: ("<資料夾>…", 1...Int.max)
        case .convert: ("<路徑>…", 1...Int.max)
        }
    }

    var options: [Option] {
        switch self {
        case .create: [.template]
        case .use: []
        case .list: [.untagged, .limit, .noPreviews, .noPlaces, .restricted, .library]
        case .show, .undo: [.restricted, .library]
        case .apply: [.dryRun, .restricted, .library]
        case .history, .addTags, .markSets, .unmarkSets, .refresh, .videos: [.library]
        case .convert: [.reencode, .library]
        }
    }

    var help: String {
        switch self {
        case .create: "用範本建立圖庫。範本是內建的名稱（生活照片、插畫與漫畫），或一個範本檔的路徑"
        case .use: "設成預設圖庫，之後可以不寫 --library"
        case .list: "列出要整理的照片（JSON）：沒有放進資料夾的，或一個資料夾裡的全部，或一張"
        case .show: "列出一張照片的記錄（JSON）"
        case .apply: "照計畫搬移、改名、寫標籤"
        case .undo: "復原一次整理，或 app 做的一次修改"
        case .history: "列出最近 20 次修改和它們的代號"
        case .addTags: "把標籤加進標籤清單，例如 地點|京都"
        case .markSets: "把資料夾設成套圖，例如一話漫畫或一本掃描的書"
        case .unmarkSets: "取消資料夾的套圖"
        case .refresh: "更新照片清單"
        case .videos: "看哪些影片不能播放，要怎麼轉檔"
        case .convert: "把不能播放的影片轉成新檔，原檔留著"
        }
    }
}

enum Option: String, CaseIterable {
    case library = "--library"
    case template = "--template"
    case untagged = "--untagged"
    case limit = "--limit"
    case noPreviews = "--no-previews"
    case noPlaces = "--no-places"
    case restricted = "--restricted"
    case dryRun = "--dry-run"
    case reencode = "--reencode"

    /// What has to follow the option, or nil.
    var value: String? {
        switch self {
        case .library: "<資料夾>"
        case .template: "<名稱或檔案>"
        case .limit: "<張數>"
        default: nil
        }
    }

    var help: String {
        switch self {
        case .library: "圖庫的資料夾。沒有寫就用預設圖庫"
        case .template: "建立圖庫用的範本"
        case .untagged: "只列沒有標籤的"
        case .limit: "只列前面這麼多張，並說後面還有幾張"
        case .noPreviews: "不做預覽圖，也不從雲端硬碟抓檔案"
        case .noPlaces: "不查地名"
        case .restricted: "連受限制的照片也全部說、全部做。只有使用者可以決定"
        case .dryRun: "只說會做什麼，什麼都不動"
        case .reencode: "可以重新壓縮畫面，畫質會變差一點"
        }
    }
}

/// One call of the tool, as it was written.
struct Arguments {
    let command: Command
    /// What follows the command and belongs to no option.
    private(set) var names: [String] = []
    private var options: [Option: String] = [:]

    init(_ arguments: [String]) throws {
        guard let command = arguments.first.flatMap(Command.init) else {
            throw Refusal(usage: "沒有「\(arguments.first ?? "")」這個指令")
        }
        self.command = command
        var rest = arguments.dropFirst()
        while let next = rest.popFirst() {
            guard next.hasPrefix("--") else {
                names.append(next)
                continue
            }
            guard let option = Option(rawValue: next), command.options.contains(option) else {
                throw Refusal(usage: "\(command.rawValue) 沒有「\(next)」這個選項")
            }
            options[option] = ""
            if let value = option.value {
                guard let given = rest.popFirst(), !given.hasPrefix("--") else {
                    throw Refusal(usage: "\(next) 後面要寫 \(value)")
                }
                options[option] = given
            }
        }
        let (text, count) = command.parameters
        guard names.count >= count.lowerBound else {
            throw Refusal(usage: "\(command.rawValue) 後面要寫 \(text)")
        }
        guard names.count <= count.upperBound else {
            throw Refusal(usage: "\(command.rawValue) 不知道「\(names[count.upperBound])」是什麼")
        }
        if command == .create, self[.template] == nil {
            throw Refusal(usage: "create 要用 --template 說從哪個範本建立")
        }
    }

    subscript(option: Option) -> String? { options[option] }

    func has(_ option: Option) -> Bool { options[option] != nil }

    /// How many items to list, or nil for all of them.
    func limit() throws -> Int? {
        guard let text = self[.limit] else { return nil }
        guard let limit = Int(text), limit > 0 else { throw Refusal(usage: "--limit 後面要寫 1 以上的整數，不是「\(text)」") }
        return limit
    }
}

/// Why the tool itself does not do what it was asked.
struct Refusal: Error {
    let text: String

    init(_ text: String) { self.text = text }

    /// For a call that the tool does not understand.
    init(usage text: String) { self.text = text + "。用法：photocase --help" }
}

let help: String = {
    let commands = Command.allCases.map { command in
        let options = command.options.filter { $0 != .library }.map { option in
            let text = [option.rawValue, option.value].compactMap(\.self).joined(separator: " ")
            return option == .template ? text : "[\(text)]"
        }
        let usage = ([command.rawValue, command.parameters.text] + options).filter { !$0.isEmpty }
        return "  \(usage.joined(separator: " "))\n      \(command.help)"
    }
    let options = Option.allCases.map { option in
        "  \([option.rawValue, option.value].compactMap(\.self).joined(separator: " "))\n      \(option.help)"
    }
    return """
        photocase：整理一個資料夾裡的照片，搬移、改名、寫標籤，每一次都可以復原。

        指令：
        \(commands.joined(separator: "\n"))

        選項：
        \(options.joined(separator: "\n"))
          --help
              列出這些指令和選項

        <路徑> 從圖庫的資料夾寫起，例如 旅行/IMG_0001.jpg。套圖的 <資料夾> 也是，例如 漫畫/第一話。
        做完結束代碼是 0，有一部分沒做是 1，拒絕是 2。

        """
}()
