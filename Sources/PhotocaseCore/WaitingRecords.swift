import Foundation

/// A record whose file is missing: it waits for the photo that could take it.
struct WaitingRecord {
    let path: PhotoPath
    let record: Record

    /// Whether a photo without a record of its own, of the size that this one states, could take it.
    func fits(_ photo: PhotoPath) -> Bool {
        photo.folder == path.folder || photo.filename == path.filename
    }
}

/// What the logs say happened to the records, in the order in which it is applied (RECORDS-18.3).
struct RecordHistory {
    private let changes: [LoggedRecord]
    /// The last change to each photo, by the size of its file: the first of those that gave it the latest time.
    private var last: [PhotoPath: [Int: Int]] = [:]

    init(_ logs: DeviceLogs) {
        changes = logs.records
        for (index, change) in changes.enumerated() {
            guard let size = change.size else { continue }
            if let earlier = last[change.photo]?[size], changes[earlier].changed == change.changed { continue }
            last[change.photo, default: [:]][size] = index
        }
    }

    /// The photos that the logs name, in the order of their last changes.
    var photos: [PhotoPath] {
        last.flatMap { photo, sizes in sizes.values.map { (photo, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// The record that the logs make of one, or nil where they hold nothing newer. `size` is that of the photo's file,
    /// or the one that the record states when the file is missing.
    func newer(than record: Record?, of photo: PhotoPath, size: Int?) -> Record? {
        guard let size, let index = last[photo]?[size] else { return nil }
        let change = changes[index]
        if let time = record?.changed, time >= change.changed { return nil }
        return Record(filename: photo.filename, size: size, values: change.after, changed: change.changed)
    }

    /// Whether the logs show that a waiting record is a copy's, and not that of the photo that could take it. Of every
    /// change that could have led to it, back to the first ones, none is a change to the photo, and each first one
    /// started from no values, or from the values that the photo started from.
    func isOfACopy(_ waiting: WaitingRecord, of photo: PhotoPath) -> Bool {
        let changes = changes.filter { $0.size == waiting.record.size }
        guard let start = changes.first(where: { $0.photo == photo })?.before else { return false }
        /// Where one of them is under the record's own folder and name, only those count.
        func own(_ found: [Int], of path: PhotoPath) -> [Int] {
            let own = found.filter { changes[$0].photo == path }
            return own.isEmpty ? found : own
        }
        var next = own(
            changes.indices.filter {
                changes[$0].changed == waiting.record.changed && changes[$0].after == waiting.record.values
            }, of: waiting.path)
        guard !next.isEmpty else { return false }
        var seen = Set(next)
        while let index = next.popLast() {
            let change = changes[index]
            guard change.photo != photo else { return false }
            let leading = own(
                changes.indices.filter {
                    changes[$0].changed < change.changed && changes[$0].after == change.before
                }, of: change.photo)
            if leading.isEmpty, change.before != RecordValues(), change.before != start { return false }
            next += leading.filter { seen.insert($0).inserted }
        }
        return true
    }
}
