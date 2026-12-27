import Foundation
import PhotocaseCore
import Testing

/// Each device's own log of its changes, and what the logs repair in a tag file.
@Suite struct DeviceLogsTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    // MARK: - A device's changes go to its own log

    @Test func RECORDS_15_3_appendsOneLineForAChangeToTwoPhotos() throws {
        try folder.photo("旅行/京都/IMG_0001.jpg", bytes: 1200, modified: utc("2026-08-14T15:30:05.750Z"))
        try folder.photo("IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile(
            in: "旅行/京都",
            [written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["tags": ["地點|京都"]])]
        )
        let library = try folder.library(as: macBook)

        let change = try library.change(["旅行/京都/IMG_0001.jpg", "IMG_0002.jpg"], at: at("09:00")) {
            photo, values in
            if photo.filename == "IMG_0001.jpg" {
                values.rating = 4
            } else {
                values.title = "封面"
            }
        }

        #expect(Set(folder.files(under: "_photocase/logs").keys) == ["_photocase/logs/\(macBookID)/2026-12-20.jsonl"])
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        let line = try #require(lines.first)
        #expect(line["device"] as? String == "MacBook")
        #expect(line["time"] as? String == "2026-12-20T09:00:00.000Z")
        let id = try #require(line["id"] as? String)
        #expect(!id.isEmpty)
        let entries = try #require(line["records"] as? [[String: Any]])
        #expect(entries.count == 2)

        let first = try #require(entries.first { $0["filename"] as? String == "IMG_0001.jpg" })
        #expect(first["folder"] as? String == "旅行/京都")
        #expect(number(first, "size") == 1200)
        #expect(first["modified"] as? String == "2026-08-14T15:30:05.000Z")
        #expect(first["changed"] as? String == "2026-12-20T09:00:00.000Z")
        #expect(tagTexts(first["before"]) == ["地點|京都"])
        #expect((number(first["before"], "rating") ?? 0) == 0)
        #expect(tagTexts(first["after"]) == ["地點|京都"])
        #expect(number(first["after"], "rating") == 4)

        let second = try #require(entries.first { $0["filename"] as? String == "IMG_0002.jpg" })
        #expect(second["folder"] as? String == "")
        #expect(number(second, "size") == 800)
        #expect(tagTexts(second["before"]).isEmpty)
        #expect(textValue(second["before"], "title").isEmpty)
        #expect(textValue(second["after"], "title") == "封面")
        // Each side states every value, also the empty ones, and the first the time that the record had until then.
        let values: Set = ["tags", "title", "description", "rating", "source"]
        func stated(_ side: Any?) -> Set<String> { Set((side as? [String: Any] ?? [:]).keys).subtracting(["noRecord"]) }
        #expect(stated(first["before"]) == values.union(["changed"]))
        #expect((first["before"] as? [String: Any])?["changed"] as? String == "2026-12-20T08:00:00.000Z")
        #expect(stated(second["before"]) == values)
        #expect(entries.allSatisfy { stated($0["after"]) == values })

        let logged = try library.loggedChanges()
        #expect(logged.count == 1)
        #expect(logged.first?.id == id)
        #expect(logged.first?.device == macBook)
        #expect(logged.first?.time == at("09:00"))
        #expect(logged.first?.undoes == nil)
        #expect(logged.first == change)
        let after = RecordValues(tags: ["地點|京都"], rating: 4)
        let expected = LoggedRecord(
            photo: "旅行/京都/IMG_0001.jpg", size: 1200, modified: utc("2026-08-14T15:30:05.000Z"), changed: at("09:00"),
            before: RecordValues(tags: ["地點|京都"]), after: after)
        #expect(logged.first?.records.first { $0.photo == "旅行/京都/IMG_0001.jpg" } == expected)
    }

    @Test func RECORDS_15_3_appendsASecondChangeOfTheDayToTheSameFile() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library(as: macBook)
        // 00:30 and 23:59 UTC are on two days in every time zone an hour or more from UTC.
        try library.set("旅行/IMG_0001.jpg", at: at("00:30")) { $0.rating = 4 }
        let firstLine = try #require(folder.text(folder.logFile(macBook)))

        try library.set("旅行/IMG_0001.jpg", at: at("23:59:59.999")) { $0.rating = 5 }

        let text = try #require(folder.text(folder.logFile(macBook)))
        #expect(!firstLine.isEmpty)
        #expect(text.hasPrefix(firstLine))
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 2)
        #expect(lines.first?["id"] as? String != lines.last?["id"] as? String)
        #expect(lines.last?["time"] as? String == "2026-12-20T23:59:59.999Z")
        #expect(Set(folder.files(under: "_photocase/logs").keys) == ["_photocase/logs/\(macBookID)/2026-12-20.jsonl"])
    }

    @Test func RECORDS_15_3_givesTheChangesOfTwoDevicesDifferentIds() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        let mac = try folder.library(as: macBook)
        let phone = try folder.library(as: iPhone)

        let first = try #require(try mac.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 4 })
        let second = try #require(try phone.set("旅行/IMG_0002.jpg", at: at("09:00")) { $0.rating = 5 })

        #expect(first.id != second.id)
        #expect(try folder.logLines(macBook).first?["id"] as? String == first.id)
        #expect(try folder.logLines(iPhone).first?["id"] as? String == second.id)
        #expect(try mac.loggedChanges().map(\.id).sorted() == [first.id, second.id].sorted())
    }

    @Test func RECORDS_15_3_startsAFileForTheNextDayInUTC() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("23:59:59.999")) { $0.rating = 4 }
        let firstDay = try #require(folder.data(folder.logFile(macBook)))

        try library.set("旅行/IMG_0001.jpg", at: utc("2026-12-21T00:00:00.000Z")) { $0.rating = 5 }

        #expect(try folder.logLines(macBook, day: "2026-12-21").count == 1)
        #expect(folder.data(folder.logFile(macBook)) == firstDay)
        let times = try library.loggedChanges().map { stamp($0.time) }
        #expect(times == ["2026-12-20T23:59:59.999Z", "2026-12-21T00:00:00.000Z"])
    }

    @Test func RECORDS_15_3_logsTheTimeEachRecordGot() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeTagFile(in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:05"), ["rating": 3])])
        let library = try folder.library(as: macBook)

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }

        let line = try #require(try folder.logLines(macBook).first)
        #expect(line["time"] as? String == "2026-12-20T09:00:00.000Z")
        let entry = try #require((line["records"] as? [[String: Any]])?.first)
        #expect(entry["changed"] as? String == "2026-12-20T09:05:00.001Z")
        #expect(number(entry["before"], "rating") == 3)
        #expect((entry["before"] as? [String: Any])?["changed"] as? String == "2026-12-20T09:05:00.000Z")
    }

    @Test func RECORDS_15_3_logsAChangeBeforeItReplacesTheTagFile() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        let travel = folder.url.appendingPathComponent("旅行").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: travel)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: travel) }

        #expect(throws: (any Error).self) {
            try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["地點|京都"] }
        }
        let lines = try folder.logLines(macBook)
        #expect(lines.count == 1)
        #expect(tagTexts((lines.first?["records"] as? [[String: Any]])?.first?["after"]) == ["地點|京都"])
        #expect(folder.tagFiles.isEmpty)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: travel)
        try library.bringUpToDate()

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    // MARK: - Only the device's own log

    @Test func RECORDS_16_1_neverWritesAnotherDevicesLog() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.photo("旅行/IMG_0003.jpg", bytes: 900)
        var mac = try folder.library(as: macBook)
        try mac.save(try makeTagList(tags: ["人物|家人"]))
        let first = try #require(try mac.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] })
        try mac.set("旅行/IMG_0002.jpg", at: at("09:10")) { $0.rating = 5 }
        let macLogs = folder.files(under: folder.logFolder(macBook))
        #expect(!macLogs.isEmpty)
        // The cloud drive drops the MacBook's second change from the tag file.
        try folder.writeTagFile(
            in: "旅行", folder.writtenRecords(in: "旅行").filter { $0["filename"] as? String != "IMG_0002.jpg" })

        var phone = try folder.library(as: iPhone)
        try phone.set("旅行/IMG_0003.jpg", at: at("10:00")) { $0.tags = ["人物|家人"] }
        try phone.undo(first.id, at: at("10:10"))
        var tags = phone.tagList
        try tags.rename("人物|家人", to: "親人")
        try phone.save(tags, at: at("10:20"))
        try phone.bringUpToDate()

        #expect(folder.files(under: folder.logFolder(macBook)) == macLogs)
        let lines = try folder.logLines(iPhone)
        #expect(lines.count == 3)
        #expect(lines.dropFirst().first?["undoes"] as? String == first.id)
        #expect(try phone.values(of: "旅行/IMG_0001.jpg") == RecordValues())
        #expect(try phone.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 5))
        #expect(try phone.values(of: "旅行/IMG_0003.jpg") == RecordValues(tags: ["人物|親人"]))
        #expect(
            Set(folder.files(under: "_photocase/logs").keys)
                == Set(macLogs.keys).union(["_photocase/logs/\(iPhoneID)/2026-12-20.jsonl"]))
    }

    // MARK: - A device's identifier and name

    /// A folder of its own for an install's data, removed by the caller. It is not made here: the core makes it.
    func installFolder() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("photocase-test-install-\(UUID().uuidString)/Photocase", isDirectory: true)
    }

    /// The identifier an install's folder keeps, without white space around it.
    func keptIdentifier(in install: URL) -> String? {
        let text = try? String(contentsOf: install.appendingPathComponent(deviceIdentifierFile), encoding: .utf8)
        return text?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func isLowercaseUUID(_ text: String) -> Bool {
        text.wholeMatch(of: /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/) != nil
    }

    @Test func RECORDS_17_1_makesAnIdentifierOnceForAnInstall() throws {
        let install = installFolder()
        let other = installFolder()
        defer {
            try? FileManager.default.removeItem(at: install.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: other.deletingLastPathComponent())
        }

        let first = try Device.ofInstall(keptIn: install, name: "Tom 的 MacBook Air")
        let again = try Device.ofInstall(keptIn: install, name: "書房的 Mac")
        let another = try Device.ofInstall(keptIn: other, name: "Tom 的 MacBook Air")

        #expect(isLowercaseUUID(first.id))
        #expect(keptIdentifier(in: install) == first.id)
        #expect(identifierIsExcludedFromBackups(in: install))
        #expect(again.id == first.id)
        #expect(first.name == "Tom 的 MacBook Air")
        #expect(again.name == "書房的 Mac")
        #expect(isLowercaseUUID(another.id))
        #expect(another.id != first.id)
    }

    @Test func RECORDS_17_1_usesTheIdentifierThatTheInstallKeeps() throws {
        let install = installFolder()
        defer { try? FileManager.default.removeItem(at: install.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: install, withIntermediateDirectories: true)
        let kept = "0f8fad5b-d9cb-469f-a165-70867728950e"
        try Data((kept + "\n").utf8).write(to: install.appendingPathComponent(deviceIdentifierFile))

        let device = try Device.ofInstall(keptIn: install, name: "MacBook")

        #expect(device.id == kept)
        #expect(keptIdentifier(in: install) == kept)
        #expect(identifierIsExcludedFromBackups(in: install))
    }

    @Test(arguments: ["", "MacBook", "../../外面", "0F8FAD5B-D9CB-469F-A165-70867728950E"])
    func RECORDS_17_1_makesANewIdentifierWhereTheFileHoldsAnythingElse(kept: String) throws {
        let install = installFolder()
        defer { try? FileManager.default.removeItem(at: install.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: install, withIntermediateDirectories: true)
        try Data(kept.utf8).write(to: install.appendingPathComponent(deviceIdentifierFile))

        let device = try Device.ofInstall(keptIn: install, name: "MacBook")

        #expect(isLowercaseUUID(device.id))
        #expect(device.id != kept)
        #expect(keptIdentifier(in: install) == device.id)
        #expect(identifierIsExcludedFromBackups(in: install))
    }

    @Test(arguments: ["", "   "])
    func RECORDS_17_1_refusesADeviceWithoutAName(name: String) throws {
        let install = installFolder()
        defer { try? FileManager.default.removeItem(at: install.deletingLastPathComponent()) }

        #expect(throws: RecordsError.invalidDeviceName(name)) {
            try Device.ofInstall(keptIn: install, name: name)
        }
        #expect(keptIdentifier(in: install) == nil)
    }

    @Test func RECORDS_17_1_namesTheFolderOfTheLogByTheIdentifierAndWritesTheNameInTheLog() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let install = installFolder()
        defer { try? FileManager.default.removeItem(at: install.deletingLastPathComponent()) }
        // Two installs that were given the same name, one with `/` in it.
        let air = try Device.ofInstall(keptIn: install, name: "家裡/MacBook Air")
        let library = try folder.library(as: air)
        let other = try folder.library(as: device("家裡/MacBook Air", id: macBookID))

        let change = try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        try other.set("旅行/IMG_0001.jpg", at: at("09:10")) { $0.rating = 4 }

        #expect(isLowercaseUUID(air.id))
        #expect(
            Set(folder.files(under: "_photocase/logs").keys)
                == ["_photocase/logs/\(air.id)/2026-12-20.jsonl", "_photocase/logs/\(macBookID)/2026-12-20.jsonl"])
        #expect(try folder.logLines(air).first?["device"] as? String == "家裡/MacBook Air")
        #expect(change?.device == air)
        #expect(try library.loggedChanges().map(\.device.id) == [air.id, macBookID])
        #expect(try library.loggedChanges().map(\.device.name) == ["家裡/MacBook Air", "家裡/MacBook Air"])
    }

    // MARK: - A newer change in a log

    @Test func RECORDS_18_3_putsBackAChangeThatAnotherDevicesUploadReplaced() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["tags": ["地點|京都"]])])
            ]
        )
        try folder.writeTagFile(in: "旅行", [written("IMG_0002.jpg", size: 800, changed: at("09:01"), ["rating": 5])])
        let logs = folder.files(under: "_photocase/logs")
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        let first = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"]), changed: at("09:00"))
        let second = Record(
            filename: "IMG_0002.jpg", size: 800, values: RecordValues(rating: 5), changed: at("09:01"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == first)
        #expect(try library.record(of: "旅行/IMG_0002.jpg") == second)
        #expect(folder.files(under: "_photocase/logs") == logs)
    }

    @Test func RECORDS_18_3_leavesARecordThatIsNewerThanTheLogsChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("匯入/IMG_0002.jpg", bytes: 800)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [
                        logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 3]),
                        logged("匯入/IMG_0002.jpg", size: 800, changed: at("09:00"), after: ["rating": 3]),
                    ])
            ]
        )
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("10:00"), ["rating": 5])])
        try folder.writeTagFile(
            in: "匯入", [written("IMG_0002.jpg", size: 800, changed: at("08:00"), ["rating": 1])])
        let tagFile = folder.data("旅行/_photocase.json")
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        let newer = Record(filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 5), changed: at("10:00"))
        let older = Record(filename: "IMG_0002.jpg", size: 800, values: RecordValues(rating: 3), changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == newer)
        #expect(folder.data("旅行/_photocase.json") == tagFile)
        #expect(try library.record(of: "匯入/IMG_0002.jpg") == older)
    }

    @Test func RECORDS_18_3_leavesARecordOfTheSameTimeAsTheLogsChange() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [
                        logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 3]),
                        logged("旅行/IMG_0002.jpg", size: 800, changed: at("09:00:00.001"), after: ["rating": 3]),
                    ])
            ]
        )
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["rating": 5]),
                written("IMG_0002.jpg", size: 800, changed: at("09:00"), ["rating": 5]),
            ]
        )
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 3))
        #expect(try library.record(of: "旅行/IMG_0002.jpg")?.changed.map(stamp) == "2026-12-20T09:00:00.001Z")
    }

    @Test func RECORDS_18_3_appliesTheLatestOfSeveralChangesToOnePhoto() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 1])]),
                logLine(
                    id: "m2", time: at("11:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("11:00"), before: ["rating": 3],
                            after: ["rating": 2])
                    ]),
            ]
        )
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["rating": 1],
                            after: ["rating": 3])
                    ])
            ]
        )
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 2), changed: at("11:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_18_3_takesTheDeviceWhoseIdentifierComesFirstWhenTwoChangedAtTheSameTime() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 3])])
            ]
        )
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 4])])
            ]
        )
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        // The iPhone's identifier comes first; by name the MacBook would.
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 3))
    }

    @Test func RECORDS_18_3_ordersChangesByTheTimeTheyGaveTheRecordNotByTheTimeOfTheLine() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        // Both devices changed a record of 09:05 with clocks that are behind, so both gave it 09:05:00.001.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:02"),
                    [
                        logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:05:00.001"), after: ["rating": 3]),
                        logged("旅行/IMG_0002.jpg", size: 800, changed: at("09:07"), after: ["rating": 3]),
                    ])
            ]
        )
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:05:00.001"), after: ["rating": 4])]),
                logLine(
                    id: "m2", time: at("09:03"),
                    [logged("旅行/IMG_0002.jpg", size: 800, changed: at("09:06"), after: ["rating": 4])]),
            ]
        )
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 3))
        #expect(try library.record(of: "旅行/IMG_0001.jpg")?.changed.map(stamp) == "2026-12-20T09:05:00.001Z")
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 3))
        #expect(try library.record(of: "旅行/IMG_0002.jpg")?.changed == at("09:07"))
    }

    @Test func RECORDS_18_3_appliesAChangeThatClearedARecord() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("10:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["tags": ["地點|京都"]],
                            after: [:])
                    ])
            ]
        )
        try folder.writeTagFile(
            in: "旅行", [written("IMG_0001.jpg", size: 1200, changed: at("09:00"), ["tags": ["地點|京都"]])])
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        let expected = Record(filename: "IMG_0001.jpg", size: 1200, values: RecordValues(), changed: at("10:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_18_3_appliesNothingForAPhotoThatIsNotThere() throws {
        try folder.photo("京都/IMG_0001.jpg", bytes: 1500)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        // A file of the logged name and size, in another folder than the logged one.
        try folder.photo("備份/IMG_0001.jpg", bytes: 1200)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [
                        logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 3]),
                        logged("京都/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 3]),
                        logged("旅行/IMG_0002.jpg", size: 800, changed: at("09:00"), after: ["rating": 3]),
                    ])
            ]
        )
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 3))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == nil)
        #expect(try library.record(of: "京都/IMG_0001.jpg") == nil)
        #expect(try library.record(of: "備份/IMG_0001.jpg") == nil)
        #expect(folder.writtenRecords(in: "旅行").count == 1)
        #expect(folder.tagFiles == ["旅行/_photocase.json"])
    }

    @Test func RECORDS_18_3_appliesAChangeToTheRecordOfAFileThatWentMissingSoItFollowsTheFile() throws {
        // The tag file lost the change, and the photo was renamed before any device brought the library up to date.
        try folder.photo("旅行/清水寺.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        try folder.writeTagFile(
            in: "旅行",
            [
                written("IMG_0001.jpg", size: 1200, changed: at("08:00"), ["rating": 2]),
                written("IMG_0009.jpg", size: 700, changed: at("08:00"), ["rating": 2]),
            ]
        )
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["rating": 2],
                            after: ["rating": 5, "tags": ["地點|京都"]]),
                        // The record of this name states another size than the logged one: it stays as it is.
                        logged("旅行/IMG_0009.jpg", size: 900, changed: at("09:00"), after: ["rating": 5]),
                    ])
            ]
        )
        var library = try folder.library(as: iPhone)

        try library.bringUpToDate()

        let expected = Record(
            filename: "清水寺.jpg", size: 1200, values: RecordValues(tags: ["地點|京都"], rating: 5), changed: at("09:00"))
        #expect(try library.record(of: "旅行/清水寺.jpg") == expected)
        #expect(number(folder.writtenRecord("旅行/IMG_0009.jpg"), "rating") == 2)
        #expect(folder.writtenRecords(in: "旅行").count == 2)
    }

    @Test func RECORDS_18_3_appliesWhatTheDevicesOwnLogHolds() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var library = try folder.library(as: macBook)
        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        try folder.writeTagFile(in: "旅行", [])

        try library.bringUpToDate()

        let expected = Record(
            filename: "IMG_0001.jpg", size: 1200, values: RecordValues(rating: 5), changed: at("09:00"))
        #expect(try library.record(of: "旅行/IMG_0001.jpg") == expected)
    }

    @Test func RECORDS_18_3_changesNoFileTheSecondTime() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 3])])
            ]
        )
        var library = try folder.library(as: iPhone)
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 3))
        let before = folder.allFiles
        let numbers = folder.fileNumbers

        try library.bringUpToDate()

        #expect(folder.allFiles == before)
        #expect(folder.fileNumbers == numbers)
    }

    // MARK: - A line that cannot be read

    @Test func RECORDS_19_1_leavesOutALineThatCannotBeReadAndReportsTheLog() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let good = logLine(
            id: "p1", time: at("09:00"),
            [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 5])])
        let text = good + "\n" + #"{"id": "p2", "time": "2026-12-20T10:00"#
        try folder.write(text, to: folder.logFile(iPhone))
        var library = try folder.library(as: macBook)

        let report = try library.bringUpToDate()

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(rating: 5))
        #expect(report.unreadable == ["_photocase/logs/\(iPhoneID)/2026-12-20.jsonl"])
        #expect(folder.text(folder.logFile(iPhone)) == text)
        #expect(try library.loggedChanges().map(\.id) == ["p1"])
    }

    // MARK: - A library opened without a device

    @Test func RECORDS_34_1_changesNoRecordThroughALibraryOpenedWithoutADevice() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.photo("旅行/IMG_0002.jpg", bytes: 800)
        var mac = try folder.library(as: macBook)
        try mac.save(try makeTagList(tags: ["人物|家人"]))
        let change = try #require(try mac.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] })
        try mac.set("旅行/IMG_0002.jpg", at: at("09:10")) { $0.rating = 5 }
        try folder.writeTagFile(
            in: "旅行", folder.writtenRecords(in: "旅行").filter { $0["filename"] as? String != "IMG_0002.jpg" })
        var library = try folder.library(as: nil)
        let before = folder.allFiles

        #expect(throws: RecordsError.noDevice) {
            try library.set("旅行/IMG_0001.jpg", at: at("10:00")) { $0.rating = 3 }
        }
        #expect(throws: RecordsError.noDevice) {
            try library.undo(change.id, at: at("10:10"))
        }
        var tags = library.tagList
        try tags.rename("人物|家人", to: "親人")
        #expect(throws: RecordsError.noDevice) {
            try library.save(tags, at: at("10:20"))
        }
        #expect(folder.allFiles == before)
        #expect(library.tagList.tags == ["人物|家人"])

        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["人物|家人"]))
        try library.bringUpToDate()
        #expect(try library.values(of: "旅行/IMG_0002.jpg") == RecordValues(rating: 5))
    }

    @Test func RECORDS_34_1_savesATagListWhoseChangeNoRecordCarries() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        var mac = try folder.library(as: macBook)
        try mac.save(try makeTagList(tags: ["人物|同事", "人物|家人"]))
        try mac.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.tags = ["人物|家人"] }
        var library = try folder.library(as: nil)
        #expect(try library.values(of: "旅行/IMG_0001.jpg") == RecordValues(tags: ["人物|家人"]))

        var tags = library.tagList
        try tags.rename("人物|同事", to: "同仁")
        try library.save(tags, at: at("10:00"))

        #expect(try folder.library().tagList.tags == ["人物|同仁", "人物|家人"])
    }

    // MARK: - Listing the changes

    @Test func RECORDS_35_1_listsTheChangesOfEveryDeviceInTheOrderOfTheirTimes() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let dayBefore = utc("2026-12-19T23:00:00.000Z")
        try folder.writeLog(
            macBook, day: "2026-12-19",
            [
                logLine(
                    id: "m0", time: dayBefore,
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: dayBefore, after: ["rating": 4])])
            ]
        )
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: ["rating": 4],
                            after: ["rating": 1])
                    ]),
                logLine(
                    id: "m2", time: at("11:00"), undoes: "p1",
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("11:00"), before: ["rating": 3],
                            after: ["rating": 1])
                    ]),
            ]
        )
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("10:00"),
                    [
                        logged(
                            "旅行/IMG_0001.jpg", size: 1200, changed: at("10:00"), before: ["rating": 1],
                            after: ["rating": 3, "tags": ["地點|京都"], "title": "清水寺"])
                    ])
            ]
        )

        let changes = try folder.library(as: nil).loggedChanges()

        #expect(changes.map(\.id) == ["m0", "m1", "p1", "m2"])
        #expect(changes.map(\.device) == [macBook, macBook, iPhone, macBook])
        #expect(changes.map(\.undoes) == [nil, nil, nil, "p1"])
        let undo = LoggedChange(
            id: "m2", device: macBook, time: at("11:00"), undoes: "p1",
            records: [
                LoggedRecord(
                    photo: "旅行/IMG_0001.jpg", size: 1200, changed: at("11:00"), before: RecordValues(rating: 3),
                    after: RecordValues(rating: 1))
            ])
        #expect(changes.last == undo)
        let after = RecordValues(tags: ["地點|京都"], title: "清水寺", rating: 3)
        #expect(changes.dropFirst(2).first?.records.first?.after == after)
    }

    @Test func RECORDS_35_1_listsChangesOfTheSameTimeInTheOrderOfTheDevicesIdentifiers() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        try folder.writeLog(
            macBook,
            [
                logLine(
                    id: "m1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), after: ["rating": 4])]),
                logLine(
                    id: "m2", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00:00.001"), after: ["rating": 5])]),
            ]
        )
        // An entry that states no `before`, and an `after` that states one value.
        try folder.writeLog(
            iPhone,
            [
                logLine(
                    id: "p1", time: at("09:00"),
                    [logged("旅行/IMG_0001.jpg", size: 1200, changed: at("09:00"), before: nil, after: ["title": "夜景"])])
            ]
        )

        let changes = try folder.library(as: nil).loggedChanges()

        #expect(changes.map(\.id) == ["p1", "m1", "m2"])
        #expect(changes.first?.device == iPhone)
        #expect(changes.first?.records.first?.before == RecordValues())
        #expect(changes.first?.records.first?.after == RecordValues(title: "夜景"))
    }

    @Test func RECORDS_35_1_listsNoChangeForALibraryWithoutLogs() throws {
        try folder.photo("旅行/IMG_0001.jpg", bytes: 1200)
        let library = try folder.library(as: macBook)

        #expect(try library.loggedChanges().isEmpty)

        try library.set("旅行/IMG_0001.jpg", at: at("09:00")) { $0.rating = 5 }
        #expect(try library.loggedChanges().count == 1)
    }
}
