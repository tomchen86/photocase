/// How a library wants its photos organized. An agent reads these rules; the core keeps each as the text it was given.
public struct OrganizingRules: Equatable, Sendable {
    /// Which folder a photo goes to.
    public var folderRule: String
    /// Which folder a screenshot or a document goes to.
    public var screenshotsFolderRule: String
    /// Whether organizing may rename files.
    public var renaming: Bool
    /// What a renamed file is called.
    public var filenameRule: String
    /// What the library's owner tells the agent in their own words.
    public var agentInstructions: String
    /// The tags that count as restricted.
    public var restrictedTags: [TagPath]

    public init(
        folderRule: String,
        screenshotsFolderRule: String,
        renaming: Bool,
        filenameRule: String,
        agentInstructions: String,
        restrictedTags: [TagPath]
    ) {
        self.folderRule = folderRule
        self.screenshotsFolderRule = screenshotsFolderRule
        self.renaming = renaming
        self.filenameRule = filenameRule
        self.agentInstructions = agentInstructions
        self.restrictedTags = restrictedTags
    }

    /// The rules of a library whose settings state none.
    package static let defaults = OrganizingRules(
        folderRule: "{yyyy}/{yyyy}-{mm} {event}",
        screenshotsFolderRule: "截圖與文件/{yyyy}",
        renaming: false,
        filenameRule: "{date} {keywords} {original}",
        agentInstructions: "時間和地點相近的照片放在同一個事件；跨月的旅行或活動整組放在開始的那個月；看不出事件就省略 {event}。",
        restrictedTags: []
    )
}
