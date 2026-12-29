import Foundation

extension Library {
    /// Gives a photo what is recorded for a missing one that it looks like, once a person said that it is that one
    /// (VIEWER-30.1), as one change in the device's log. The record that waits stays as it is. Changes nothing where none waits
    /// any more, as where that photo is back.
    @discardableResult
    public func change(_ photo: PhotoPath, toBe missing: LookAlike, at time: Date = Date()) throws -> LoggedChange? {
        try change([photo], at: time) { records in
            let join = records.joining(missing, with: photo)
            return { join(&$1) }
        }
    }
}

extension UpToDateRecords {
    /// "[…] besides its own tags, those of the record that waits, and of the title, the description, the rating, and the source
    /// each the one of the two that was changed later (RECORDS-61.1)."
    fileprivate func joining(_ missing: LookAlike, with photo: PhotoPath) -> (inout RecordValues) -> Void {
        let waiting = which.stated.photos.indices.filter { which.file[$0] == nil && lastPlace(of: $0) == missing.photo }
            .map { (photo: $0, values: self.values(of: $0, lastAt: missing.photo)) }
        // Several that are known only from the logs can have been at one place. The person was told of these tags.
        let named = waiting.first { missing.tags.without($0.values.tags).isEmpty }
        guard let (other, new) = named ?? waiting.first else { return { _ in } }
        let own = self.photo(at: photo)
        func taking<Value: Hashable>(
            _ value: WritableKeyPath<RecordValues, Value>
        ) -> (inout RecordValues) -> Void {
            let (time, last) = (self.time(of: value, in: other), own.flatMap { self.time(of: value, in: $0) })
            return { values in
                let isEmpty = values[keyPath: value] == RecordValues()[keyPath: value]
                if time == last ? isEmpty : time.isLater(than: last) { values[keyPath: value] = new[keyPath: value] }
            }
        }
        let others =
            [taking(\.title), taking(\.description), taking(\.source)] + [taking(\.rating), taking(\.isFavorite)]
        return { values in
            for take in others { take(&values) }
            values.tags += new.tags.without(values.tags)
        }
    }
}
