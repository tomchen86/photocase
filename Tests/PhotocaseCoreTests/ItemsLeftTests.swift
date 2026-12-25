import Foundation
import Synchronization
import Testing

@testable import PhotocaseCore

/// Items that a run has begun with and has to put back.
@Suite struct ItemsLeftTests {
    /// The app brings the library up to date once the first file is at its new place, and so takes the record along. The
    /// second file cannot be moved, and the first goes back.
    @Test(arguments: [nil, 5])
    func keepTheRecordThatTheAppHadTakenAlong(rating: Int?) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "photocase-left-\(UUID().uuidString)")
        let sidecar = folder.appendingPathComponent("匯入/a.xmp")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: sidecar.path)
            try? FileManager.default.removeItem(at: folder)
        }
        try FileManager.default.createDirectory(
            at: sidecar.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a photo".utf8).write(to: folder.appendingPathComponent("匯入/a.png"))
        try Data("no XMP".utf8).write(to: sidecar)
        let device = Device(id: "11111111-1111-4111-8111-111111111111", name: "MacBook")
        var library = try Library.open(folder, as: device)
        try library.change(["匯入/a.png"]) { _, values in (values.title, values.rating) = ("清水寺", 3) }
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: sidecar.path)

        var item: [String: Any] = ["path": "匯入/a.png", "folder": "旅行"]
        item["rating"] = rating
        let plan = try JSONSerialization.data(withJSONObject: ["items": [item]])
        let updates = Mutex(0)
        let report = try await library.organize(by: plan) { step in
            guard case .move("匯入/a.xmp", _) = step else { return }
            #expect(throws: Never.self) {
                var app = try Library.open(folder, as: Device(id: UUID().uuidString.lowercased(), name: "iPhone"))
                try app.bringUpToDate()
                #expect(try app.record(of: "旅行/a.png")?.values.title == "清水寺")
            }
            updates.withLock { $0 += 1 }
        }

        #expect(report.left.map(\.photo) == ["匯入/a.png"] && updates.withLock { $0 } == 1)
        for _ in 1...2 {
            let values = try library.record(of: "匯入/a.png")?.values
            #expect(values?.title == "清水寺" && values?.rating == 3)
            try library.bringUpToDate()
        }
    }
}
