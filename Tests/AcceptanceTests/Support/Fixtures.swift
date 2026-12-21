import PhotocaseCore
import Testing

/// A tag list with these tags and categories. The categories above each one are added on the way, so
/// `tags: ["角色|原神|胡桃"]` also adds the categories `角色` and `角色|原神`.
func makeTagList(tags: [TagPath] = [], categories: [TagPath] = []) throws -> TagList {
    var list = TagList()
    func addCategory(_ path: TagPath) throws {
        guard let name = path.names.last, !list.categories.contains(path) else { return }
        if let above = parent(of: path) {
            try addCategory(above)
        }
        try list.addCategory(name, in: parent(of: path))
    }
    for category in categories {
        try addCategory(category)
    }
    for tag in tags {
        guard let name = tag.names.last else { continue }
        if let category = parent(of: tag) {
            try addCategory(category)
        }
        try list.addTag(name, in: parent(of: tag))
    }
    return list
}

/// The category a path is in, or nil for a path at the top level.
func parent(of path: TagPath) -> TagPath? {
    path.names.count > 1 ? TagPath(names: Array(path.names.dropLast())) : nil
}

/// The top-level categories of a tag list, in its order.
func topLevelCategories(of tagList: TagList) -> [TagPath] {
    tagList.categories.filter { $0.names.count == 1 }
}

/// One of the templates that come with the core.
func builtInTemplate(_ name: String) throws -> Template {
    try #require(Template.builtIn.first { $0.name == name }, "no built-in template is named \(name)")
}

/// The organizing rules of a library whose settings state none.
let defaultRules = OrganizingRules(
    folderRule: "{yyyy}/{yyyy}-{mm} {event}",
    screenshotsFolderRule: "截圖與文件/{yyyy}",
    renaming: false,
    filenameRule: "{date} {keywords} {original}",
    agentInstructions: "時間和地點相近的照片放在同一個事件；跨月的旅行或活動整組放在開始的那個月；看不出事件就省略 {event}。",
    restrictedTags: []
)

/// Organizing rules in which every rule differs from its default.
let rulesOfTheirOwn = OrganizingRules(
    folderRule: "{yyyy}/{mm}",
    screenshotsFolderRule: "截圖/{yyyy}",
    renaming: true,
    filenameRule: "{date} {original}",
    agentInstructions: "同一趟旅行放在一起。",
    restrictedTags: ["人物|家人"]
)

/// A category that has neither a colour nor an icon.
let noStyle = CategoryStyle(color: nil, icon: nil)

/// What the built-in template 生活照片 holds.
enum EverydayPhotos {
    static let topLevelCategories: [TagPath] = ["地點", "人物", "主題", "場景", "活動", "類型"]

    static let styles: [(category: TagPath, style: CategoryStyle)] = [
        ("地點", CategoryStyle(color: "red", icon: "mappin.and.ellipse")),
        ("人物", CategoryStyle(color: "orange", icon: "person.2.fill")),
        ("主題", CategoryStyle(color: "purple", icon: "sparkles")),
        ("場景", CategoryStyle(color: "green", icon: "mountain.2.fill")),
        ("活動", CategoryStyle(color: "blue", icon: "figure.walk")),
        ("類型", CategoryStyle(color: "teal", icon: "square.stack.fill")),
    ]

    static let categories: Set<TagPath> = [
        "地點",
        "人物",
        "主題", "主題|動物", "主題|食物", "主題|自然",
        "場景", "場景|戶外", "場景|室內", "場景|時段",
        "活動", "活動|運動",
        "類型", "類型|文件",
    ]

    static let tags: Set<TagPath> = [
        "人物|家人", "人物|朋友", "人物|同事",
        "主題|交通工具", "主題|建築",
        "主題|動物|貓", "主題|動物|狗", "主題|動物|鳥",
        "主題|食物|甜點", "主題|食物|飲料", "主題|食物|料理",
        "主題|自然|花", "主題|自然|植物", "主題|自然|天空",
        "場景|戶外|海邊", "場景|戶外|山", "場景|戶外|街景", "場景|戶外|公園",
        "場景|室內|餐廳", "場景|室內|咖啡廳", "場景|室內|家",
        "場景|時段|日出", "場景|時段|日落", "場景|時段|夜景",
        "活動|旅行", "活動|聚餐", "活動|生日", "活動|婚禮", "活動|畢業", "活動|演唱會", "活動|展覽",
        "活動|運動|登山", "活動|運動|跑步",
        "類型|截圖", "類型|螢幕錄影", "類型|白板", "類型|筆記",
        "類型|文件|收據", "類型|文件|發票", "類型|文件|票券",
    ]

    static let rules = defaultRules
}

/// What the built-in template 插畫與動漫收藏 holds.
enum IllustrationAndAnime {
    static let topLevelCategories: [TagPath] = ["類型", "作品", "角色", "作者", "人物", "服裝", "主題", "分級"]

    static let styles: [(category: TagPath, style: CategoryStyle)] = [
        ("類型", CategoryStyle(color: "blue", icon: "square.stack.fill")),
        ("作品", CategoryStyle(color: "purple", icon: "books.vertical.fill")),
        ("角色", CategoryStyle(color: "pink", icon: "theatermasks.fill")),
        ("作者", CategoryStyle(color: "orange", icon: "paintbrush.pointed.fill")),
        ("人物", CategoryStyle(color: "mint", icon: "person.fill")),
        ("服裝", CategoryStyle(color: "teal", icon: "tshirt.fill")),
        ("主題", CategoryStyle(color: "indigo", icon: "sparkles")),
        ("分級", CategoryStyle(color: "red", icon: "exclamationmark.shield.fill")),
    ]

    static let categories: Set<TagPath> = [
        "類型",
        "作品",
        "角色", "角色|原創", "角色|原神", "角色|鬼滅之刃",
        "作者",
        "人物",
        "服裝",
        "主題", "主題|節日", "主題|季節", "主題|場景", "主題|人數",
        "分級",
    ]

    static let tags: Set<TagPath> = [
        "類型|插畫", "類型|漫畫", "類型|寫真", "類型|Cosplay", "類型|影片", "類型|動圖", "類型|設定集",
        "作品|原創", "作品|原神", "作品|鬼滅之刃",
        "角色|原神|雷電將軍", "角色|原神|胡桃",
        "角色|鬼滅之刃|竈門禰豆子",
        "服裝|水手服", "服裝|西裝制服", "服裝|泳裝", "服裝|和服", "服裝|浴衣", "服裝|女僕裝", "服裝|禮服", "服裝|便服", "服裝|運動服",
        "主題|節日|聖誕", "主題|節日|萬聖節", "主題|節日|新年",
        "主題|季節|春", "主題|季節|夏", "主題|季節|秋", "主題|季節|冬",
        "主題|場景|海邊", "主題|場景|教室", "主題|場景|城市", "主題|場景|夜景",
        "主題|人數|單人", "主題|人數|多人",
        "分級|全年齡", "分級|限制級",
    ]

    static var rules: OrganizingRules {
        var rules = defaultRules
        rules.restrictedTags = ["分級|限制級"]
        return rules
    }
}
