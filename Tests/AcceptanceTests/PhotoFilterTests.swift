import PhotocaseCore
import Testing

/// What a filter finds, what it hides, and the number of items beside each of its options.
@Suite struct PhotoFilterTests {
    /// The paths of the items that a filter finds, in the order of the items.
    func found(_ filter: PhotoFilter, in items: [PhotoItem]) -> [String] {
        items.filter(filter.matches).map(\.photo.path)
    }

    // MARK: - Kinds, formats, and ratings

    @Test func SEARCH_15_1_findsAnyOfTheChosenKindsAndFormats() {
        let items = [
            item("1", kind: .video, format: "mp4"), item("2", kind: .animated, format: "gif"),
            item("3", kind: .animated, format: "webp"), item("4", format: "jpg"), item("5", format: "webp"),
        ]

        #expect(found(PhotoFilter(kinds: [.video]), in: items) == ["1"])
        #expect(found(PhotoFilter(kinds: [.video, .photo]), in: items) == ["1", "4", "5"])
        #expect(found(PhotoFilter(formats: ["webp"]), in: items) == ["3", "5"])
        #expect(found(PhotoFilter(kinds: [.video], formats: ["gif"]), in: items) == ["1", "2"])
        #expect(found(PhotoFilter(), in: items) == ["1", "2", "3", "4", "5"])
    }

    @Test func SEARCH_15_1_findsARatingOrAHigherOne() {
        let items =
            [2, 3, 5, 0].map { item("\($0)", record: .holding(rating: $0)) }
            + [item("no record"), item("not known", record: .unreadable)]

        #expect(found(PhotoFilter(minimumRating: 3), in: items) == ["3", "5"])
        #expect(found(PhotoFilter(minimumRating: 1), in: items) == ["2", "3", "5"])
    }

    // MARK: - Tags

    static let tagged: [PhotoItem] = [
        item("A", record: .holding(["角色|原神|胡桃", "類型|插畫"])),
        item("B", record: .holding(["角色|原神|胡桃", "角色|原神|鍾離"])),
        item("C", record: .holding(["角色|崩壞|符華", "類型|Cosplay"])),
        item("D", files: ["D", "D.CR2"], record: .holding(["角色扮演|服裝"]), otherTags: ["類型|插畫"]),
        item("E", record: .holding()),
        item("F", record: .unreadable),
    ]

    static let tagFilters: [(filter: PhotoFilter, finds: String)] = [
        (PhotoFilter(requiredTags: ["角色|原神|胡桃"]), "AB"),
        (PhotoFilter(requiredTags: ["角色|原神|胡桃", "類型|插畫"], requirement: .all), "A"),
        (PhotoFilter(requiredTags: ["角色|原神|鍾離", "類型|插畫"], requirement: .any), "AB"),
        (PhotoFilter(requiredTags: ["角色"]), "ABC"),
        (PhotoFilter(requiredTags: ["角色|原神", "類型"], requirement: .all), "A"),
        (PhotoFilter(requiredTags: ["角色|原神", "類型"], requirement: .any), "ABC"),
        (PhotoFilter(requiredTags: ["类型|ｃｏｓｐｌａｙ"]), "C"),
        (PhotoFilter(excludedTags: ["角色|原神|鍾離"]), "ACDEF"),
        (PhotoFilter(excludedTags: ["角色|原神|鍾離", "類型|插畫"]), "CDEF"),
        (PhotoFilter(excludedTags: ["角色"]), "DEF"),
        (PhotoFilter(requiredTags: ["角色"], excludedTags: ["類型"]), "B"),
        (PhotoFilter(untaggedOnly: true), "E"),
    ]

    @Test(arguments: tagFilters)
    func SEARCH_15_1_findsByTagsAndCategories(filter: PhotoFilter, finds: String) {
        #expect(found(filter, in: Self.tagged).joined() == finds)
    }

    @Test func SEARCH_15_1_needsEveryConditionThatIsSet() {
        let items = [
            item("1", record: .holding(["類型|插畫"], rating: 4)),
            item("2", record: .holding(["類型|插畫"], rating: 2)),
            item("3", kind: .video, format: "mp4", record: .holding(["類型|插畫"], rating: 4)),
            item("4", record: .holding(rating: 4)),
        ]
        let filter = PhotoFilter(kinds: [.photo], minimumRating: 3, requiredTags: ["類型|插畫"])

        #expect(found(filter, in: items) == ["1"])
    }

    // MARK: - Hiding restricted items

    @Test(
        arguments: [
            (["分級|限制級"], ["全年齡", "分級說明", "no record"]),
            (["分級"], ["分級說明", "no record"]),
            (
                [],
                [
                    "限制級", "限制级", "R18", "全年齡", "分級說明", "no record, other", "插畫, other", "not known",
                    "no record",
                ]
            ),
        ] as [([TagPath], [String])])
    func SEARCH_16_1_hidesWhatIsOrMayBeRestricted(restricted: [TagPath], shown: [String]) {
        let items = [
            item("限制級", record: .holding(["分級|限制級", "類型|插畫"])),
            item("限制级", record: .holding(["分级|限制级"])),
            item("R18", record: .holding(["分級|限制級|R18"])),
            item("全年齡", record: .holding(["分級|全年齡"])),
            item("分級說明", record: .holding(["分級說明|限制級"])),
            item("no record, other", otherTags: ["分級|限制級"]),
            item("插畫, other", record: .holding(["類型|插畫"]), otherTags: ["地點|京都", "分級|限制級"]),
            item("not known", record: .unreadable),
            item("no record"),
        ]

        #expect(found(PhotoFilter(hiddenTags: restricted), in: items) == shown)
    }

    @Test func SEARCH_16_1_hidesWhateverElseIsChosen() {
        let items = [
            item("1", record: .holding(["分級|限制級", "類型|插畫"])), item("2", record: .holding(["類型|插畫"])),
        ]

        for required: [TagPath] in [["類型|插畫"], ["分級|限制級", "類型|插畫"]] {
            let filter = PhotoFilter(requiredTags: required, requirement: .any, hiddenTags: ["分級|限制級"])
            #expect(found(filter, in: items) == ["2"], "\(required.map(\.text))")
        }
    }

    // MARK: - The number beside each option

    static let counted: [PhotoItem] = [
        item("1", record: .holding(["角色|原神|胡桃", "角色|原神|鍾離"], rating: 5)),
        item("2", format: "png", record: .holding(["角色|原神|胡桃", "分級|限制級"], rating: 3)),
        item("3", kind: .video, format: "mp4", record: .holding(["角色|崩壞|符華"])),
        item("4", kind: .animated, format: "png"),
        item("5", record: .holding(rating: 1), otherTags: ["分級|限制級"]),
    ]

    static let numbers: [(option: FilterOption, all: Int, hiding: Int)] = [
        (.kind(.photo), 3, 1), (.kind(.video), 1, 1), (.kind(.animated), 1, 1), (.kind(.raw), 0, 0),
        (.format("jpg"), 2, 1), (.format("png"), 2, 1), (.format("mp4"), 1, 1), (.format("gif"), 0, 0),
        (.minimumRating(1), 3, 1), (.minimumRating(2), 2, 1), (.minimumRating(3), 2, 1), (.minimumRating(4), 1, 1),
        (.minimumRating(5), 1, 1),
        (.tag("角色"), 3, 2), (.tag("角色|原神"), 2, 1), (.tag("角色|原神|胡桃"), 2, 1),
        (.tag("角色|原神|鍾離"), 1, 1), (.tag("角色|原神|钟离"), 1, 1), (.tag("分級|限制級"), 1, 0),
        (.tag("地點"), 0, 0), (.untagged, 2, 1),
    ]

    @Test func SEARCH_17_1_countsTheItemsOfEachOption() {
        let all = FilterCounts(of: Self.counted)
        let hiding = FilterCounts(of: Self.counted, hiddenTags: ["分級|限制級"])

        for (option, number, numberWhileHiding) in Self.numbers {
            #expect(all.count(option) == number, "\(option)")
            #expect(hiding.count(option) == numberWhileHiding, "\(option), while restricted items are hidden")
        }
    }
}
