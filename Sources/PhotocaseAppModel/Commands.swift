extension Command {
    /// - Parameters:
    ///   - isViewing: Whether a photo is open, which some commands are about then.
    ///   - isSelecting: Whether `select` ends the selecting.
    ///   - arePrivate: Whether `makePrivate` ends that (EDITING-18.1).
    ///   - areFavorite: Whether `favorite` takes the hearts away (EDITING-19.1).
    ///   - skip: How many seconds to go back or forward in a video.
    func title(
        isViewing: Bool, isSelecting: Bool = false, arePrivate: Bool = false, areFavorite: Bool = false, skip: Int = 5
    ) -> String {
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
        case .larger: isViewing ? text("放大照片") : text("放大縮圖")
        case .smaller: isViewing ? text("縮小照片") : text("縮小縮圖")
        case .square: text("以正方形顯示縮圖")
        case .playsAnimated: text("播放動圖")
        case .includeSubfolders: text("顯示子資料夾中的照片")
        case .hideRestricted: text("隱藏私密照片")
        case .sortMenu: text("排序")
        case .folderSortMenu: text("排序資料夾")
        case .stackSets: text("疊起套圖")
        case .saveAsTemplate: text("把這個照片庫存成範本…")
        case .importTemplate: text("匯入範本檔…")
        case .addTag: text("新增標籤…")
        case .addCategory: text("新增分類…")
        case .filter: text("篩選")
        case .search: text("搜尋")
        case .openPhoto: text("打開照片")
        case .previous: text("上一張")
        case .next: text("下一張")
        case .details: text("資訊")
        case .actualSize: text("符合視窗／原始大小")
        case .playPause: text("播放／暫停")
        case .row: text("顯示縮圖列")
        case .skipBack: text("倒轉 \(skip) 秒")
        case .skipForward: text("快轉 \(skip) 秒")
        case .loop: text("循環播放")
        case .tags: text("標籤")
        case .rate0: text("清除星等")
        case .rate1: text("評 1 顆星")
        case .rate2: text("評 2 顆星")
        case .rate3: text("評 3 顆星")
        case .rate4: text("評 4 顆星")
        case .rate5: text("評 5 顆星")
        case .fewerStars: text("少一顆星")
        case .moreStars: text("多一顆星")
        case .select: isSelecting ? text("完成") : text("選取")
        case .selectAll: text("全選")
        case .selectNone: text("取消全選")
        case .copy: text("拷貝")
        case .share: text("分享…")
        case .makePrivate: arePrivate ? text("取消私密") : text("設為私密")
        case .favorite: areFavorite ? text("從喜好項目中移除") : text("加入喜好項目")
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
        case .libraryMenu, .square, .playsAnimated, .sortMenu, .stackSets, .folderSortMenu, .saveAsTemplate,
            .importTemplate:
            nil
        case .addTag: "⌘N"
        case .addCategory: "⇧⌘N"
        case .filter: "⌥⌘F"
        case .search: "⌘F"
        case .openPhoto: "⌘↓"
        case .previous: "←"
        case .next: "→"
        case .details: "⌘I"
        case .actualSize: "Z"
        case .playPause: "⌥Space"
        case .row: "⌥S"
        case .rate0: "⌥0"
        case .rate1: "⌥1"
        case .rate2: "⌥2"
        case .rate3: "⌥3"
        case .rate4: "⌥4"
        case .rate5: "⌥5"
        case .fewerStars: "⌥["
        case .moreStars: "⌥]"
        case .selectAll: "⌘A"
        case .selectNone: "⇧⌘A"
        case .copy: "⌘C"
        case .favorite: "."
        case .select, .share, .tags, .makePrivate: nil
        case .skipBack: "⌥←"
        case .skipForward: "⌥→"
        case .loop: "⌥L"
        }
    }

    /// What it does, and its key (BROWSE-33.3).
    func help(
        isViewing: Bool, isSelecting: Bool = false, arePrivate: Bool = false, areFavorite: Bool = false
    ) -> String {
        let explanation = explanation(
            isViewing: isViewing, isSelecting: isSelecting, arePrivate: arePrivate, areFavorite: areFavorite)
        return key.map { text("\(explanation)（\($0)）") } ?? explanation
    }

    private func explanation(isViewing: Bool, isSelecting: Bool, arePrivate: Bool, areFavorite: Bool) -> String {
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
        case .larger: isViewing ? text("把照片放大一半") : text("把縮圖放大一級")
        case .smaller: isViewing ? text("把照片縮小回去，最小是整張都看得到") : text("把縮圖縮小一級")
        case .square: text("以正方形或完整比例顯示縮圖")
        case .playsAnimated: text("在縮圖中播放或暫停動圖")
        case .includeSubfolders: text("看一個資料夾時，也顯示它裡面各個資料夾的照片")
        case .hideRestricted: text("不顯示有私密標籤的照片，也不算進張數。剛加進來的照片，在讀到它的標籤以前可能會短暫出現")
        case .sortMenu: text("選擇照片的排列順序，以及縮圖怎麼顯示")
        case .folderSortMenu: text("選擇資料夾的排列順序，整個照片庫都一樣")
        case .stackSets: text("把每個套圖的照片疊成一格，打開來一頁一頁看")
        case .saveAsTemplate: text("把分類、標籤和整理規則存成範本，其他照片庫也可以套用")
        case .importTemplate: text("選一個範本檔，加進這個照片庫的範本")
        case .addTag: text("新增一個可以標在照片上的標籤")
        case .addCategory: text("新增一個用來放標籤的分類")
        case .filter: text("顯示或隱藏照片上面那一排篩選條件。隱藏時條件還是有效")
        case .search: text("在現在看的地方找照片：檔名、資料夾、標題、描述、來源和標籤")
        case .openPhoto: text("打開選取的照片")
        case .previous: text("看前面那一張")
        case .next: text("看後面那一張")
        case .details: text("顯示或收起這張照片的標籤、日期、尺寸等等")
        case .actualSize: text("在整張都看得到和原始大小之間切換")
        case .playPause: text("播放影片，或是暫停")
        case .row: text("在照片下面顯示或隱藏一排縮圖")
        case .skipBack: text("回到影片前面一點的地方。按右鍵或長按可以選秒數")
        case .skipForward: text("跳到影片後面一點的地方。按右鍵或長按可以選秒數")
        case .loop: text("影片播完就從頭再播一次")
        case .tags: text("打開資訊，幫這張照片加標籤")
        case .rate0: text("拿掉這張照片的星等")
        case .rate1, .rate2, .rate3, .rate4, .rate5: text("給這張照片這麼多顆星")
        case .fewerStars: text("把這張照片的星等減一顆")
        case .moreStars: text("把這張照片的星等加一顆")
        case .select: isSelecting ? text("結束選取，不再選取任何照片") : text("選取好幾張照片，再一起拷貝或分享")
        case .selectAll: text("選取這裡的每一張照片")
        case .selectNone: text("不再選取任何照片")
        case .copy: isViewing ? text("拷貝這張照片的檔案，可以貼到其他 App") : text("拷貝選取的照片，可以貼到其他 App")
        case .share: isViewing ? text("把這張照片傳給別人或其他 App") : text("把選取的照片傳給別人或其他 App")
        case .makePrivate:
            arePrivate ? text("拿掉這些照片的私密標籤，之後不再隱藏") : text("給這些照片私密標籤，「隱藏私密照片」打開時就不顯示")
        case .favorite: areFavorite ? text("拿掉這些照片的愛心") : text("給這些照片一顆愛心，之後在「喜好項目」裡找得到")
        }
    }
}
