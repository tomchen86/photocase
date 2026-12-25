import Foundation
import PhotocaseCore
import Testing

/// The text that a person reads when the core refuses something.
@Suite struct ErrorTextsTests {
    /// Every error that the core reports, with what its text has to name.
    static let errors: [(error: any Error, names: [String])] = [
        (LibraryError.unreadable(file: "_photocase/settings.json"), ["_photocase/settings.json"]),
        (LibraryError.notDownloaded(file: "_photocase/settings.json"), ["_photocase/settings.json"]),
        (LibraryError.concurrentChange(file: "旅行/_photocase.json"), ["旅行/_photocase.json"]),
        (LibraryError.missing(file: "_photocase/settings.json"), ["_photocase/settings.json"]),
        (LibraryError.foundNoPhotos, []),
        (LibraryError.alreadyALibrary, []),
        (LibraryError.invalidTemplateName("旅行/京都"), ["旅行/京都"]),
        (LibraryError.noTemplate(named: "旅行"), ["旅行"]),
        (RecordsError.invalidDeviceName("  "), []),
        (RecordsError.noDevice, []),
        (RecordsError.notAPhoto("旅行/IMG_0009.jpg"), ["旅行/IMG_0009.jpg"]),
        (RecordsError.invalidRating(6), ["6"]),
        (RecordsError.invalidTag("地點||京都"), ["地點||京都"]),
        (
            RecordsError.noLoggedChange(id: "cccccccc-0000-4000-8000-000000000001"),
            ["cccccccc-0000-4000-8000-000000000001"]
        ),
        (TagListError.invalidName("A|B"), ["A|B"]),
        (TagListError.notInTagList("地點|京都"), ["地點|京都"]),
        (TagListError.tagHoldsNothing("地點|京都"), ["地點|京都"]),
        (TagListError.nameTaken(by: TagListItem(.tag, "類型|Cosplay")), ["類型|Cosplay"]),
        (TagListError.nameTaken(by: TagListItem(.category, "類型|Cosplay")), ["類型|Cosplay"]),
        (TagListError.mergeInstead(item: nil, existing: "類型|插畫"), ["類型|插畫"]),
        (TagListError.mergeInstead(item: "類型|圖畫", existing: "類型|插畫"), ["類型|圖畫", "類型|插畫"]),
        (TagListError.insideItself, []),
        (TagListError.notATopLevelCategory("場景|戶外"), ["場景|戶外"]),
        (TagListError.differentKinds, []),
        (TagListError.holdsUnknown(TagListItem(.tag, "場景|海邊")), ["場景|海邊"]),
        (LibraryPathError.nothingThere("大阪"), ["大阪"]),
        (
            PlanError(mistakes: [
                PlanMistake(item: 0, path: "IMG_0001.jpg", field: "rating", explanation: "評分只能是 0 到 5，不能是 7"),
                PlanMistake(item: 2, path: "封面.png", field: "tags", explanation: "標籤清單沒有「地點|大阪」"),
            ]),
            ["IMG_0001.jpg", "rating", "評分只能是 0 到 5，不能是 7", "封面.png", "tags", "標籤清單沒有「地點|大阪」"]
        ),
        (
            AddingTagsError(refused: [
                RefusedTag(tag: "角色|原神", reason: .nameTaken(by: TagListItem(.category, "角色|原神"))),
                RefusedTag(tag: "類型|cosplay", reason: .mergeInstead(item: nil, existing: "類型|Cosplay")),
            ]), ["角色|原神", "類型|cosplay", "類型|Cosplay"]
        ),
        (ConversionError.notAVideo("a.mkv"), ["a.mkv"]),
        (ConversionError.plays("a.mkv"), ["a.mkv"]),
        (ConversionError.damaged("a.mkv"), ["a.mkv"]),
        (ConversionError.notDownloaded("a.mkv"), ["a.mkv"]),
        (ConversionError.needsNewPicture("a.mkv"), ["a.mkv"]),
        (ConversionError.noConverter, []),
        (ConversionError.nameTaken("a.mkv"), ["a.mkv"]),
        (ConversionError.changed("a.mkv"), ["a.mkv"]),
        (ConversionError.failed("a.mkv"), ["a.mkv"]),
        (ConversionError.stillDoesNotPlay("a.mkv"), ["a.mkv"]),
    ]

    @Test func ORGANIZE_30_1_givesEveryErrorATextOfItsOwn() {
        for (error, names) in Self.errors {
            let text = error.localizedDescription
            #expect(isChinese(text), "\(error): \(text)")
            #expect(names.allSatisfy { text.contains($0) }, "\(error): \(text)")
        }
        #expect(Set(Self.errors.map(\.error.localizedDescription)).count == Self.errors.count)
    }
}
