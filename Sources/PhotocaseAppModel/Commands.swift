extension Command {
    var title: String {
        switch self {
        case .addLibrary: text("加入照片庫…")
        case .libraryMenu: text("照片庫")
        case .settings: text("設定…")
        case .back: text("返回")
        case .showAllPhotos: Place.allPhotos.title
        case .showUnfiled: Place.unfiled.title
        case .showUntagged: Place.untagged.title
        case .showAllTags: Place.allTags.title
        case .refresh: text("重新整理")
        case .larger: text("放大縮圖")
        case .smaller: text("縮小縮圖")
        case .square: text("以正方形顯示縮圖")
        case .includeSubfolders: text("顯示子資料夾中的照片")
        case .hideRestricted: text("隱藏私密照片")
        case .sortMenu: text("排序")
        case .addTag, .addCategory, .saveAsTemplate, .importTemplate: ""
        case .filter, .search: ""
        case .openPhoto, .previous, .next, .details, .actualSize, .playPause, .row: ""
        case .rate0, .rate1, .rate2, .rate3, .rate4, .rate5, .fewerStars, .moreStars: ""
        }
    }

    /// The same in every language, as the keys on the keyboard are.
    var key: String? {
        switch self {
        case .addLibrary: "⌘O"
        case .settings: "⌘,"
        case .back: "⌘["
        case .showAllPhotos: "⌘1"
        case .showUnfiled: "⌘2"
        case .showAllTags: "⌘3"
        case .showUntagged: "⌘4"
        case .refresh: "⌘R"
        case .larger: "⌘+"
        case .smaller: "⌘−"
        case .includeSubfolders: "⌥⌘S"
        case .hideRestricted: "⇧⌘H"
        case .libraryMenu, .square, .sortMenu, .filter, .search: nil
        case .addTag, .addCategory, .saveAsTemplate, .importTemplate: nil
        case .openPhoto, .previous, .next, .details, .actualSize, .playPause, .row: nil
        case .rate0, .rate1, .rate2, .rate3, .rate4, .rate5, .fewerStars, .moreStars: nil
        }
    }

    /// What it does, and its key (BROWSE-33.3).
    var help: String {
        key.map { text("\(explanation)（\($0)）") } ?? explanation
    }

    private var explanation: String {
        switch self {
        case .addLibrary: text("選一個資料夾，當作照片庫打開")
        case .libraryMenu: text("切換、加入或移除照片庫")
        case .settings: text("設定這個照片庫的整理規則和私密標籤")
        case .back: text("回到剛才的地方")
        case .showAllPhotos: text("顯示這個照片庫的全部照片")
        case .showUnfiled: text("顯示不在任何資料夾裡的照片")
        case .showUntagged: text("顯示沒有標籤的照片")
        case .showAllTags: text("列出所有分類和標籤")
        case .refresh: text("重新讀取這個照片庫，找出新增和更動過的照片")
        case .larger: text("把縮圖放大一級")
        case .smaller: text("把縮圖縮小一級")
        case .square: text("把縮圖裁成正方形，關掉時顯示整張照片")
        case .includeSubfolders: text("看一個資料夾時，也顯示它裡面各個資料夾的照片")
        case .hideRestricted: text("不顯示有私密標籤的照片，也不算進張數。剛加進來的照片，在讀到它的標籤以前可能會短暫出現")
        case .sortMenu: text("選擇照片的排列順序，以及縮圖怎麼顯示")
        case .addTag, .addCategory, .saveAsTemplate, .importTemplate: ""
        case .filter, .search: ""
        case .openPhoto, .previous, .next, .details, .actualSize, .playPause, .row: ""
        case .rate0, .rate1, .rate2, .rate3, .rate4, .rate5, .fewerStars, .moreStars: ""
        }
    }
}
