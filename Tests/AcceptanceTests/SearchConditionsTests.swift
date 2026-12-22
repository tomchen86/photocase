import PhotocaseCore
import Testing

/// The conditions with `#` and the dates with `@`, and what an item without the data does.
@Suite struct SearchConditionsTests {
    // MARK: - Conditions without a value

    @Test(arguments: [
        ("#photo", "photo.png"), ("#ani", "animated.png"), ("#raw", "raw.cr2"), ("#video", "video.mov"),
        ("#VIDEO", "video.mov"),
    ])
    func SEARCH_6_1_findsAKind(condition: String, path: String) {
        let items = [
            item("photo.png", kind: .photo, format: "png"), item("animated.png", kind: .animated, format: "png"),
            item("raw.cr2", kind: .raw, format: "cr2"), item("video.mov", kind: .video, format: "mov"),
        ]

        #expect(found(condition, in: items) == [path])
    }

    /// Each extension of a photo, a raw, and a video, with its format.
    static let formats: [(ending: String, format: String)] =
        [
            ("jpeg", "jpg"), ("heif", "heic"), ("hif", "heic"), ("tif", "tiff"), ("mpeg", "mpg"), ("m2ts", "mts"),
        ]
        + [
            "jpg", "heic", "png", "apng", "tiff", "gif", "webp", "avif", "jxl", "bmp", "psd", "dng", "cr2", "cr3",
            "nef", "arw", "raf", "orf", "rw2", "mov", "mp4", "m4v", "3gp", "3g2", "avi", "mkv", "webm", "mpg", "wmv",
            "flv", "mts",
        ].map { ($0, $0) }

    @Test func SEARCH_6_1_findsAFormatByEachOfItsExtensions() {
        let raws = ["dng", "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2"]
        let videos = [
            "mov", "mp4", "m4v", "3gp", "3g2", "avi", "mkv", "webm", "mpg", "wmv", "flv", "mts",
        ]
        let items = Set(Self.formats.map(\.format)).sorted().map { format in
            let kind: PhotoKind = raws.contains(format) ? .raw : videos.contains(format) ? .video : .photo
            return item("\(format) 1", kind: kind, format: format)
        }
        #expect(Self.formats.count == 37)

        for (ending, format) in Self.formats {
            #expect(found("#\(ending)", in: items) == ["\(format) 1"], "#\(ending)")
        }
    }

    @Test(arguments: [("#portrait", "portrait.jpg"), ("#landscape", "landscape.jpg"), ("#square", "square.jpg")])
    func SEARCH_6_1_findsAnOrientation(condition: String, path: String) {
        let items = [
            item("portrait.jpg", width: 600, height: 800), item("landscape.jpg", width: 800, height: 600),
            item("square.jpg", width: 700, height: 700),
        ]

        #expect(found(condition, in: items) == [path])
    }

    @Test(arguments: ["tag", "title", "caption", "source", "location", "rating", "camera"])
    func SEARCH_6_1_findsWhatIsThere(name: String) {
        let items = [
            item("tag", record: .holding(["待整理"])),
            item("title", record: .holding(title: "夜")),
            item("caption", record: .holding(description: "夜")),
            item("source", record: .holding(source: "夜")),
            item("location", place: Coordinates(latitude: 0, longitude: 0)),
            item("rating", record: .holding(rating: 1)),
            item("camera", camera: "Canon EOS R5"),
            item("none", files: ["none", "none.CR2"], record: .holding(), otherTags: ["待整理"]),
        ]

        #expect(found("#\(name)", in: items) == [name])
    }

    // MARK: - Numbers

    @Test(arguments: [
        ("#rating>=4", ["4", "5"]),
        ("#rating>4", ["5"]),
        ("#rating<3", ["1", "2"]),
        ("#rating<=2", ["1", "2"]),
        ("#rating=3", ["3"]),
        ("#rating=2-4", ["2", "3", "4"]),
        ("#rating=4-2", ["2", "3", "4"]),
        ("#rating=\"2－4\"", ["2", "3", "4"]),
        ("#rating=0", ["0", "no record"]),
        ("#rating<=0", ["0", "no record"]),
        ("#rating=0-2", ["0", "no record", "1", "2"]),
        ("#rating=2-0", ["0", "no record", "1", "2"]),
        ("-#rating>=3", ["0", "no record", "not known", "1", "2"]),
    ])
    func SEARCH_8_1_comparesRatings(condition: String, paths: [String]) {
        let items =
            [item("0", record: .holding()), item("no record"), item("not known", record: .unreadable)]
            + (1...5).map { item("\($0)", record: .holding(rating: $0)) }

        #expect(found(condition, in: items) == paths)
    }

    @Test(arguments: [
        ("#duration=90", [90.7]),
        ("#duration=90s", [90.7]),
        ("#duration=1.5m", [90.7]),
        ("#duration=1:30", [90.7]),
        ("#duration=1.5M", [90.7]),
        ("#duration<1m", [59.9]),
        ("#duration<=1:30", [59.9, 60, 89.2, 90.7]),
        ("#duration>1:30", [91, 1800, 3600, 5450]),
        ("#duration=30m-1h", [1800, 3600]),
        ("#duration=1h-30m", [1800, 3600]),
        ("#duration=1:30:50", [5450]),
        ("#duration>=90:00", [5450]),
    ])
    func SEARCH_8_1_comparesDurations(condition: String, seconds: [Double]) {
        let items = [59.9, 60, 89.2, 90.7, 91, 1800, 3600, 5450].map { (length: Double) in
            item("\(length)", kind: .video, format: "mov", duration: length)
        }

        #expect(found(condition, in: items) == seconds.map { "\($0)" })
    }

    @Test(arguments: [
        ("#filesize<1000", [999]),
        ("#filesize<1kb", [999]),
        ("#filesize<1K", [999]),
        ("#filesize=1.5mb", [1_500_000]),
        ("#filesize=1500000", [1_500_000]),
        ("#filesize=1000-1.5mb", [1000, 1_500_000]),
        ("#filesize=1m-8.2m", [1_500_000, 8_200_000]),
        ("#filesize>150MB", [2_000_000_000]),
        ("#filesize>=2gb", [2_000_000_000]),
        ("#filesize>1g", [2_000_000_000]),
    ])
    func SEARCH_8_1_comparesFileSizes(condition: String, sizes: [Int]) {
        let items = [999, 1000, 1_500_000, 8_200_000, 150_000_000, 2_000_000_000].map { item("\($0)", size: $0) }

        #expect(found(condition, in: items) == sizes.map { "\($0)" })
    }

    @Test(arguments: [("#duration", "h"), ("#duration", ":00"), ("#filesize", "gb"), ("#width", "")])
    func SEARCH_8_1_comparesWithNumbersLargerThanAnyItemHas(name: String, unit: String) {
        let items = [item("a", kind: .video, format: "mov", size: 1000, width: 800, height: 600, duration: 60)]

        for (sign, paths) in [("<", ["a"]), (">", [])] {
            let expression = SearchExpression("\(name)\(sign)99999999999999999999\(unit)")
            #expect(expression.problems.isEmpty)
            #expect(items.filter(expression.matches).map(\.photo.path) == paths)
        }
    }

    @Test(arguments: [
        ("#width>=3000", ["a"]), ("#height>=3000", ["b"]), ("#width=800-2999", ["b", "c"]), ("#height<2000", ["c"]),
    ])
    func SEARCH_8_1_comparesPixels(condition: String, paths: [String]) {
        let items = [
            item("a", width: 3000, height: 2000), item("b", width: 2999, height: 3000),
            item("c", width: 800, height: 600),
        ]

        #expect(found(condition, in: items) == paths)
    }

    // MARK: - Dates

    static let times = [
        "2024-02-29 12:00:00", "2024-12-31 23:59:59", "2025-01-01 00:00:00", "2025-02-28 23:59:59",
        "2025-03-01 00:00:00", "2025-03-13 23:59:59", "2025-03-14 00:00:00", "2025-03-14 23:59:59",
        "2025-03-15 00:00:00", "2025-03-31 23:59:59", "2025-04-01 00:00:00", "2025-10-05 12:00:00",
        "2025-12-31 23:59:59", "2026-01-01 00:00:00",
    ]

    @Test(arguments: [
        ("@2025", "2025-01-01 00:00:00", "2025-12-31 23:59:59"),
        ("@2025/3", "2025-03-01 00:00:00", "2025-03-31 23:59:59"),
        ("@2025/03", "2025-03-01 00:00:00", "2025-03-31 23:59:59"),
        ("@\"2025/3\"", "2025-03-01 00:00:00", "2025-03-31 23:59:59"),
        ("@2025/1", "2025-01-01 00:00:00", "2025-01-31 23:59:59"),
        ("@2025/3/14", "2025-03-14 00:00:00", "2025-03-14 23:59:59"),
        ("@2024/2/29", "2024-02-29 00:00:00", "2024-02-29 23:59:59"),
        ("@2025/1-2025/3", "2025-01-01 00:00:00", "2025-03-31 23:59:59"),
        ("@2025/3-2025/1", "2025-01-01 00:00:00", "2025-03-31 23:59:59"),
        ("@2024-2025/3/14", "2024-01-01 00:00:00", "2025-03-14 23:59:59"),
        ("@2025-2025/3", "2025-01-01 00:00:00", "2025-03-31 23:59:59"),
        ("@2025/3-2025", "2025-03-01 00:00:00", "2025-12-31 23:59:59"),
    ])
    func SEARCH_9_1_findsWhatWasTakenInADate(date: String, from: String, to: String) {
        // Only the first one's date is the file's.
        let items = Self.times.map { item($0, taken: $0, dateFrom: $0 == Self.times[0] ? .file : .photo) }

        // Written like this, times are in the order of their text.
        #expect(found(date, in: items) == Self.times.filter { from <= $0 && $0 <= to })
    }

    // MARK: - Items without the data

    @Test(arguments: [
        "#portrait", "#landscape", "#square", "#tag", "#title", "#caption", "#source", "#location", "#rating",
        "#camera", "#title:a", "#caption:a", "#source:a", "#tag:a", "#folder:a", "#camera:a", "#rating<3",
        "#rating>=1", "#duration<1h", "#duration>=0", "#width<9999", "#width>=0", "#height<9999", "#height>=0",
        "@2025", "@1000-9999",
    ])
    func SEARCH_10_1_findsNoItemThatLacksTheData(condition: String) {
        let items = [
            item("a.jpg", contents: .pending),
            item("aa.jpg", contents: .pending, record: .unreadable),
        ]

        #expect(found(condition, in: items).isEmpty)
        #expect(found("-\(condition)", in: items) == ["a.jpg", "aa.jpg"])
    }
}
