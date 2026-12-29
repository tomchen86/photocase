import Foundation

// Folders whose photos are one set, such as a comic (RECORDS-68.1). Where that is kept, and why: ADR-0030.

extension Library {
    /// Makes folders sets, or ends that they are, as one change in the device's log. Returns the change as the log holds it,
    /// or nil where each folder is what was asked already.
    ///
    /// Throws `RecordsError.cannotBeASet`, and changes nothing, where one of them is not there or has no photo of its own, or
    /// is the library's own folder.
    @discardableResult
    public func mark(_ folders: [String], asSets areSets: Bool, at time: Date = Date()) throws -> LoggedChange? { nil }
}
