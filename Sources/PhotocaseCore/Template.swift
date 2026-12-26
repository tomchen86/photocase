import Foundation

/// A set of categories, tags, and organizing rules that a library can be created from or that can be applied to one.
public struct Template: Sendable {
    /// The template's name. A saved template's file is named after it.
    public var name: String
    /// The template's categories and tags.
    public var tagList: TagList
    /// The template's organizing rules.
    public var rules: OrganizingRules

    public init(name: String, tagList: TagList, rules: OrganizingRules) {
        self.name = name
        self.tagList = tagList
        self.rules = rules
    }

    /// The bytes that a file from elsewhere can have, which is room for some 30,000 tags. What the core makes of a file
    /// can take a hundred times as much, and an iPhone ends an app that takes too much.
    static let sizeLimit = 1_000_000

    /// Reads a file that is in no library: a template, or a tag list (LIBRARY-40.1). Throws `LibraryError.unreadable` with
    /// the file's name where it is neither. Waits until a drive has fetched the file.
    public static func read(_ file: URL) throws -> Template {
        let filename = file.lastPathComponent
        // Whatever else there is, such as a pipe, could give no end of bytes, or keep us waiting for the first.
        func check(_ url: URL) throws {
            var info = stat()
            guard stat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= sizeLimit else {
                throw UnexpectedContent()
            }
        }
        do {
            // The system already waits for a pipe before it is our turn.
            try check(file)
            let data = try Coordination.access(file, reading: []) { url in
                try check(url)
                return try Data(contentsOf: url)
            }
            let isNamedJSON = file.pathExtension.lowercased() == "json"
            return try Template(
                name: isNamedJSON ? file.deletingPathExtension().lastPathComponent : filename,
                fromElsewhere: JSONObject(data: data, nestingLimit: nestingLimit))
        } catch {
            throw LibraryError.unreadable(file: filename)
        }
    }

    /// Reads a template from a file, such as one that a library saved. It is called what the file is called.
    public init(contentsOf file: URL) throws {
        self = try Library.parse(file.path) {
            try Template(
                name: file.deletingPathExtension().lastPathComponent, json: JSONObject(data: Data(contentsOf: file)))
        }
    }

    /// The templates that come with the core.
    public static var builtIn: [Template] {
        [everydayPhotos, illustrationAndAnime]
    }

    private static let everydayPhotos = Template(
        name: "生活照片",
        tagList: TagList(
            root: CategoryNode(
                name: "",
                categories: [
                    category("地點", color: "red", icon: "mappin.and.ellipse"),
                    category("人物", color: "orange", icon: "person.2.fill", tags: ["家人", "朋友", "同事"]),
                    category(
                        "主題",
                        color: "purple",
                        icon: "sparkles",
                        tags: ["交通工具", "建築"],
                        categories: [
                            category("動物", tags: ["貓", "狗", "鳥"]),
                            category("食物", tags: ["甜點", "飲料", "料理"]),
                            category("自然", tags: ["花", "植物", "天空"]),
                        ]
                    ),
                    category(
                        "場景",
                        color: "green",
                        icon: "mountain.2.fill",
                        categories: [
                            category("戶外", tags: ["海邊", "山", "街景", "公園"]),
                            category("室內", tags: ["餐廳", "咖啡廳", "家"]),
                            category("時段", tags: ["日出", "日落", "夜景"]),
                        ]
                    ),
                    category(
                        "活動",
                        color: "blue",
                        icon: "figure.walk",
                        tags: ["旅行", "聚餐", "生日", "婚禮", "畢業", "演唱會", "展覽"],
                        categories: [category("運動", tags: ["登山", "跑步"])]
                    ),
                    category(
                        "類型",
                        color: "teal",
                        icon: "square.stack.fill",
                        tags: ["截圖", "螢幕錄影", "白板", "筆記"],
                        categories: [category("文件", tags: ["收據", "發票", "票券"])]
                    ),
                ]
            ),
            pinned: nil
        ),
        rules: .defaults
    )

    private static let illustrationAndAnime = Template(
        name: "插畫與動漫收藏",
        tagList: TagList(
            root: CategoryNode(
                name: "",
                categories: [
                    category(
                        "類型",
                        color: "blue",
                        icon: "square.stack.fill",
                        tags: ["插畫", "漫畫", "寫真", "Cosplay", "影片", "動圖", "設定集"]
                    ),
                    category("作品", color: "purple", icon: "books.vertical.fill", tags: ["原創", "原神", "鬼滅之刃"]),
                    category(
                        "角色",
                        color: "pink",
                        icon: "theatermasks.fill",
                        categories: [
                            category("原創"),
                            category("原神", tags: ["雷電將軍", "胡桃"]),
                            category("鬼滅之刃", tags: ["竈門禰豆子"]),
                        ]
                    ),
                    category("作者", color: "orange", icon: "paintbrush.pointed.fill"),
                    category("人物", color: "mint", icon: "person.fill"),
                    category(
                        "服裝",
                        color: "teal",
                        icon: "tshirt.fill",
                        tags: ["水手服", "西裝制服", "泳裝", "和服", "浴衣", "女僕裝", "禮服", "便服", "運動服"]
                    ),
                    category(
                        "主題",
                        color: "indigo",
                        icon: "sparkles",
                        categories: [
                            category("節日", tags: ["聖誕", "萬聖節", "新年"]),
                            category("季節", tags: ["春", "夏", "秋", "冬"]),
                            category("場景", tags: ["海邊", "教室", "城市", "夜景"]),
                            category("人數", tags: ["單人", "多人"]),
                        ]
                    ),
                    category("分級", color: "red", icon: "exclamationmark.shield.fill", tags: ["全年齡", "限制級"]),
                ]
            ),
            pinned: nil
        ),
        rules: {
            var rules = OrganizingRules.defaults
            rules.restrictedTags = ["分級|限制級"]
            return rules
        }()
    )

    private static func category(
        _ name: String,
        color: String? = nil,
        icon: String? = nil,
        tags: [String] = [],
        categories: [CategoryNode] = []
    ) -> CategoryNode {
        CategoryNode(name: name, color: color, icon: icon, tags: tags, categories: categories)
    }
}
