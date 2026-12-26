import Foundation
import PhotocaseCore
import Testing

/// Which videos the app plays, and how the others are converted.
@Suite struct VideoConversionTests {
    let folder: TestFolder
    let drive: TestCloudDrive

    init() throws {
        folder = try TestFolder()
        drive = TestCloudDrive(folder)
    }

    /// What the app does with each video, by its path.
    func check(_ part: String = "", with converter: TestConverter?) async throws -> [String: CheckedVideo.Finding] {
        var library = try folder.library(in: drive)
        let videos = try await library.checkVideos(in: part, with: converter)
        return Dictionary(videos.map { ($0.video.path, $0.finding) }, uniquingKeysWith: { first, _ in first })
    }

    @discardableResult
    func convert(_ video: PhotoPath, newPicture: Bool = false, with converter: TestConverter?) async throws -> PhotoPath
    {
        var library = try folder.library(in: drive)
        return try await library.convert(video, newPicture: newPicture, with: converter, at: at("10:00"))
    }

    // MARK: - Checking

    @Test func ORGANIZE_23_1_saysWhichVideosPlay() async throws {
        try folder.fixture("phone.mov", to: "phone.mov")
        try folder.fixture("utc.mp4", to: "旅行/utc.mp4")
        try folder.fixture("clip.webm", to: "旅行/clip.webm")
        try folder.fixture("clip.mkv", to: "旅行/a.mkv")
        try folder.fixture("nodate.mp4", to: "旅行/a.mp4")
        try folder.image("a.jpg")

        let all = try await check(with: TestConverter())
        let some = try await check("旅行", with: nil)

        #expect(
            all == [
                "phone.mov": .plays, "旅行/utc.mp4": .plays, "旅行/clip.webm": .plays, "旅行/a.mp4": .plays,
            ])
        #expect(some == all.filter { $0.key != "phone.mov" })
    }

    /// Videos that the app does not play.
    func addVideos() throws {
        for (fixture, name) in [
            ("vp9.mp4", "1.mp4"), ("hev1.mp4", "2.mp4"), ("h264-10bit.mp4", "3.mp4"), ("clip.mkv", "4.mkv"),
            ("clip.mkv", "5.mkv"), ("clip.mkv", "6.mkv"),
        ] {
            try folder.fixture(fixture, to: name)
        }
    }

    let codecs = [
        "1.mp4": VideoCodecs(picture: "vp9", pixelFormat: "yuv420p", sound: nil),
        "2.mp4": VideoCodecs(picture: "hevc", pixelFormat: "yuv420p", sound: nil),
        "3.mp4": VideoCodecs(picture: "h264", pixelFormat: "yuv420p10le", sound: nil),
        "4.mkv": VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: "aac"),
        "5.mkv": VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: "opus"),
        "6.mkv": VideoCodecs(picture: "av1", pixelFormat: "yuv420p", sound: "aac"),
    ]

    @Test func ORGANIZE_23_1_saysWhatAConversionWouldMakeNew() async throws {
        try addVideos()

        let with = try await check(with: TestConverter(codecs))
        let without = try await check(with: nil)

        let known: [String: CheckedVideo.Finding] = [
            "1.mp4": .needs(.picture), "2.mp4": .needs(.container), "3.mp4": .needs(.picture),
        ]
        #expect(
            with
                == known.merging(["4.mkv": .needs(.container), "5.mkv": .needs(.sound), "6.mkv": .needs(.picture)]) {
                    $1
                })
        #expect(
            without
                == known.merging(["4.mkv": .needsConverter, "5.mkv": .needsConverter, "6.mkv": .needsConverter]) { $1 })
    }

    @Test(arguments: ["hevc", "h264"], ["aac", "ac3", "eac3", "alac", "mp3", "flac", "vorbis"])
    func ORGANIZE_23_1_keepsTheSoundThatTheSystemPlays(picture: String, sound: String) async throws {
        try folder.fixture("clip.mkv", to: "4.mkv")
        let codecs = VideoCodecs(picture: picture, pixelFormat: "yuv420p", sound: sound)

        let found = try await check(with: TestConverter(["4.mkv": codecs]))

        #expect(found == ["4.mkv": .needs(["flac", "vorbis"].contains(sound) ? .sound : .container)])
    }

    @Test func ORGANIZE_23_1_saysWhichVideosAreDamagedOrNotHere() async throws {
        try folder.photo("damaged.mp4", bytes: 1200)
        try folder.fixture("utc.mp4", to: "cloud.mp4")
        drive.setNotDownloaded(["cloud.mp4"], arriving: ["cloud.mp4"])

        let found = try await check(with: TestConverter())

        #expect(found == ["damaged.mp4": .damaged, "cloud.mp4": .notDownloaded])
        #expect(drive.downloads == [])
    }

    // MARK: - Converting

    @Test func ORGANIZE_24_1_putsAConvertedCopyBesideTheOriginal() async throws {
        let modified = utc("2026-03-05T20:15:30.000Z")
        try folder.fixture("clip.mkv", to: "旅行/a.mkv")
        try folder.setModified("旅行/a.mkv", modified)
        try folder.fixture("hev1.mp4", to: "旅行/b.mp4")
        try folder.library().set("旅行/a.mkv", at: at("08:00")) {
            $0.tags = ["地點|京都"]
            $0.rating = 4
        }
        let (before, records) = (folder.photoFiles, try folder.allRecords())
        let converter = TestConverter(["a.mkv": codecs["4.mkv"], "b.mp4": codecs["2.mp4"]].compactMapValues(\.self))

        let first = try await convert("旅行/a.mkv", with: converter)
        let second = try await convert("旅行/b.mp4", with: converter)

        #expect(first == "旅行/a.mp4" && second == "旅行/b.mov")
        let files = folder.photoFiles
        #expect(Set(files.keys) == ["旅行/a.mkv", "旅行/b.mp4", "旅行/a.mp4", "旅行/b.mov"])
        #expect(files.filter { before[$0.key] != nil } == before)
        #expect(files["旅行/a.mp4"]?.modified.first == Int(modified.timeIntervalSince1970))
        #expect(converter.calls.map(\.conversion) == [.container, .container])
        // Nobody sees a file that is not whole yet, wherever in the library it would be.
        let library = folder.url.resolvingSymlinksInPath().path
        #expect(converter.calls.allSatisfy { !($0.folder + "/").hasPrefix(library + "/") })
        var expected = records
        expected["旅行/a.mp4"] = Record(
            filename: "a.mp4", size: files["旅行/a.mp4"]?.bytes.count, values: RecordValues(tags: ["地點|京都"], rating: 4),
            changed: at("10:00"))
        #expect(try folder.allRecords() == expected)

        let list = try await folder.refresh().list
        #expect(list.paths == ["旅行/a.mp4", "旅行/b.mov"])
        #expect(list.items.allSatisfy { $0.playback == .plays })
    }

    @Test func ORGANIZE_24_1_logsTheValuesAsAChangeThatCanBeUndone() async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        try folder.library().set("a.mkv", at: at("08:00")) { $0.rating = 4 }

        try await convert("a.mkv", with: TestConverter(["a.mkv": codecs["4.mkv"]].compactMapValues(\.self)))

        let change = try #require(try folder.library().loggedChanges().last)
        #expect(change.records.map(\.photo) == ["a.mp4"])
        #expect(change.records.first?.after == RecordValues(rating: 4))
        try #require(change.records.first?.photo == "a.mp4")
        try folder.undo(change.id)
        #expect(folder.contents.isSuperset(of: ["a.mkv", "a.mp4"]))
        #expect(try folder.allValues() == ["a.mkv": RecordValues(rating: 4)])
    }

    /// Somebody marks the original as private while it is converted, or its tag file is gone for the moment.
    @Test(arguments: [true, false])
    func ORGANIZE_24_1_givesTheCopyWhatTheOriginalHasThen(isPrivate: Bool) async throws {
        try folder.fixture("clip.mkv", to: "旅行/a.mkv")
        try folder.write(#"{"records": [{"filename": "a.mkv", "rating": 3}]}"#, to: "旅行/_photocase.json")
        let folder = folder
        let converter = TestConverter(["a.mkv": codecs["4.mkv"]].compactMapValues(\.self)) {
            guard isPrivate else { return try folder.remove("旅行/_photocase.json") }
            try folder.library(as: iPhone).set("旅行/a.mkv", at: at("09:00")) { $0.tags = ["分級|限制級"] }
        }

        try await convert("旅行/a.mkv", with: converter)

        let tags: [TagPath] = isPrivate ? ["分級|限制級"] : []
        #expect(try folder.library().values(of: "旅行/a.mp4") == RecordValues(tags: tags, rating: 3))
    }

    /// How a video is coded says nothing about what it shows.
    @Test func ORGANIZE_19_1_treatsARestrictedVideoLikeAnyOther() async throws {
        try folder.setTags(["分級|限制級"])
        try folder.setRules { $0.restrictedTags = ["分級|限制級"] }
        try folder.fixture("clip.mkv", to: "a.mkv")
        let values = RecordValues(tags: ["分級|限制級"], title: "秘密")
        try folder.library().set("a.mkv", at: at("08:00")) { $0 = values }
        let converter = TestConverter(["a.mkv": codecs["4.mkv"]].compactMapValues(\.self))

        #expect(try await check(with: converter) == ["a.mkv": .needs(.container)])
        #expect(try await convert("a.mkv", with: converter) == "a.mp4")

        #expect(try folder.allValues() == ["a.mkv": values, "a.mp4": values])
    }

    @Test func ORGANIZE_25_1_makesANewPictureOnlyWhenAsked() async throws {
        try folder.fixture("vp9.mp4", to: "vp9.mp4")
        let converter = TestConverter(["vp9.mp4": VideoCodecs(picture: "vp9", pixelFormat: "yuv420p", sound: nil)])

        await #expect(throws: ConversionError.needsNewPicture("vp9.mp4")) {
            try await convert("vp9.mp4", with: converter)
        }
        #expect(Set(folder.photoFiles.keys) == ["vp9.mp4"])
        #expect(converter.calls.isEmpty)

        #expect(try await convert("vp9.mp4", newPicture: true, with: converter) == "vp9.mov")
        #expect(converter.calls.map(\.conversion) == [.picture])
        #expect(try await folder.refresh().list["vp9.mov"]?.playback == .plays)
    }

    @Test func ORGANIZE_25_1_replacesNoFileThatComesWhileItConverts() async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        let folder = folder
        let codecs = VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: nil)
        let converter = TestConverter(["a.mkv": codecs]) { try folder.photo("a.mp4", bytes: 55) }

        await #expect(throws: ConversionError.nameTaken("a.mp4")) { try await convert("a.mkv", with: converter) }

        #expect(converter.calls.count == 1)
        #expect(Set(folder.photoFiles.keys) == ["a.mkv", "a.mp4"])
        #expect(folder.data("a.mp4")?.count == 55)
    }

    /// Somebody can have hidden the original where it is now, and a copy at its old place would show.
    @Test(arguments: [false, true]) func ORGANIZE_25_1_addsNoCopyOfAVideoThatIsGone(isReplaced: Bool) async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        let folder = folder
        let codecs = VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: nil)
        let converter = TestConverter(["a.mkv": codecs]) {
            try folder.move("a.mkv", to: "旅行/a.mkv")
            if isReplaced { try folder.photo("a.mkv", bytes: 55) }
        }

        await #expect(throws: ConversionError.changed("a.mkv")) { try await convert("a.mkv", with: converter) }

        #expect(Set(folder.photoFiles.keys) == Set(["旅行/a.mkv"] + (isReplaced ? ["a.mkv"] : [])))
    }

    /// Where the new file got this name, the video would come beside the record of the new one, and show.
    @Test(arguments: ["a.mp4", "A.MP4"], [false, true])
    func ORGANIZE_25_1_keepsTheRecordOfAVideoThatHasNotCome(name: String, comesMeanwhile: Bool) async throws {
        try folder.fixture("clip.mkv", to: "a.mkv")
        let folder = folder
        let addRecord: @Sendable () throws -> Void = {
            try folder.writeTagFile([written(name, size: 4711, changed: at("08:00"), ["tags": ["分級|限制級"]])])
        }
        if !comesMeanwhile { try addRecord() }
        let codecs = VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: nil)
        let converter = TestConverter(["a.mkv": codecs]) { if comesMeanwhile { try addRecord() } }

        await #expect(throws: ConversionError.nameTaken(PhotoPath(name))) {
            try await convert("a.mkv", with: converter)
        }

        #expect(Set(folder.photoFiles.keys) == ["a.mkv"])
        #expect(try folder.allValues() == [name: RecordValues(tags: ["分級|限制級"])])
    }

    /// Nobody can say which values the new file should get.
    @Test func ORGANIZE_25_1_convertsNothingWhereTheTagFileCannotBeRead() async throws {
        try folder.fixture("clip.mkv", to: "旅行/a.mkv")
        try folder.write(#"{"records": ["#, to: "旅行/_photocase.json")
        try await folder.refresh(in: drive)
        let before = folder.state
        let converter = TestConverter(["a.mkv": VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: nil)])

        await #expect(throws: LibraryError.unreadable(file: "旅行/_photocase.json")) {
            try await convert("旅行/a.mkv", with: converter)
        }

        #expect(folder.state == before)
    }

    /// A conversion that cannot be done, and why.
    struct Refusal: Sendable, CustomTestStringConvertible {
        var video: PhotoPath
        var other: String?
        var converter: TestConverter.Result? = .playable
        var error: ConversionError

        var testDescription: String { "\(error)" }
    }

    @Test(arguments: [
        Refusal(video: "photo.jpg", error: .notAVideo("photo.jpg")),
        Refusal(video: "missing.mkv", error: .notAVideo("missing.mkv")),
        Refusal(video: "plays.mp4", error: .plays("plays.mp4")),
        Refusal(video: "damaged.mp4", error: .damaged("damaged.mp4")),
        Refusal(video: "cloud.mkv", error: .notDownloaded("cloud.mkv")),
        Refusal(video: "a.mkv", converter: nil, error: .noConverter),
        Refusal(video: "a.mkv", other: "A.MP4", error: .nameTaken("A.MP4")),
        Refusal(video: "a.mkv", converter: .broken, error: .failed("a.mkv")),
        Refusal(video: "a.mkv", converter: .unplayable, error: .stillDoesNotPlay("a.mkv")),
    ])
    func ORGANIZE_25_1_leavesTheLibraryAsItIs(refusal: Refusal) async throws {
        try folder.image("photo.jpg")
        try folder.fixture("utc.mp4", to: "plays.mp4")
        try folder.photo("damaged.mp4", bytes: 1200)
        try folder.fixture("clip.mkv", to: "cloud.mkv")
        try folder.fixture("clip.mkv", to: "a.mkv")
        if let other = refusal.other {
            try folder.fixture("nodate.mp4", to: other)
        }
        try folder.library().set("a.mkv", at: at("08:00")) { $0.rating = 4 }
        drive.setNotDownloaded(["cloud.mkv"])
        try await folder.refresh(in: drive)
        let before = folder.state
        let codecs = VideoCodecs(picture: "h264", pixelFormat: "yuv420p", sound: nil)
        let converter = refusal.converter.map { TestConverter(["a.mkv": codecs, "cloud.mkv": codecs], gives: $0) }

        await #expect(throws: refusal.error) { try await convert(refusal.video, with: converter) }

        #expect(folder.state == before)
    }
}

/// Stands in for ffmpeg: says how each video is coded, and writes one of the committed videos as the converted copy.
final class TestConverter: VideoConverter, @unchecked Sendable {
    /// What a conversion gives.
    enum Result: Sendable {
        case playable
        /// It fails when it has written a part of the file.
        case broken
        case unplayable
    }

    struct Call {
        var conversion: VideoConversion
        /// The folder in which the copy was to be written.
        var folder: String
    }

    private let known: [String: VideoCodecs]
    private let result: Result
    /// What another program does while the video is converted.
    private let meanwhile: (@Sendable () throws -> Void)?
    private let lock = NSLock()
    private var kept: [Call] = []

    init(
        _ codecs: [String: VideoCodecs] = [:], gives result: Result = .playable,
        meanwhile: (@Sendable () throws -> Void)? = nil
    ) {
        known = codecs
        self.result = result
        self.meanwhile = meanwhile
    }

    var calls: [Call] {
        lock.withLock { kept }
    }

    func codecs(of video: URL) async throws -> VideoCodecs {
        guard let codecs = known[video.lastPathComponent] else { throw CocoaError(.fileReadUnknown) }
        return codecs
    }

    func convert(_ video: URL, to copy: URL, making conversion: VideoConversion) async throws {
        let folder = copy.deletingLastPathComponent().resolvingSymlinksInPath().path
        lock.withLock { kept.append(Call(conversion: conversion, folder: folder)) }
        if result == .broken {
            try Data(repeating: 0, count: 100).write(to: copy)
            throw CocoaError(.fileWriteUnknown)
        }
        let fixtures = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let name = result == .playable ? "utc.mp4" : "vp9.mp4"
        try FileManager.default.copyItem(at: fixtures.appendingPathComponent(name), to: copy)
        try meanwhile?()
    }
}
