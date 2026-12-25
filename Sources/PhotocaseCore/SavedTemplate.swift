import Foundation

/// A template that is saved in a library, read without opening that, which would read its tag list and maybe its logs.
package struct SavedTemplate: Sendable {
    package let template: Template
    /// What its file holds.
    package let contents: Data
    /// Whether the file has something that the app does not know in a template, where any name can be.
    package let holdsMore: Bool
    /// What the library restricts. Nil where its settings are not there, or cannot be read.
    package let restrictedTags: [TagPath]?

    /// The names of those that a library has.
    package static func names(in folder: URL) throws -> [String] {
        try library(in: folder, SystemCloudDrive()).templateNames()
    }

    /// Throws where the library has no such template that can be read.
    /// - Parameter readsLogs: Whether the logs are read too, which can restrict what the settings do not have yet. That
    ///   takes longer.
    package init(_ name: String, in folder: URL, _ cloudDrive: any CloudDrive, readsLogs: Bool) throws {
        let library = Self.library(in: folder, cloudDrive)
        let file = Library.templateFile(name)
        contents = try library.readMetadata(file, at: library.metadataURL(file))
        let object = try Library.parse(file) { [contents] in
            try JSONObject(data: contents, nestingLimit: Template.nestingLimit)
        }
        template = try Library.parse(file) { try Template(name: name, json: object) }
        var known = JSONObject()
        template.write(into: &known)
        holdsMore = known != object
        // After the template, so that what is restricted is never older than its names.
        restrictedTags = try? library.restrictedTags(readingLogs: readsLogs)
    }

    private static func library(in folder: URL, _ cloudDrive: any CloudDrive) -> Library {
        Library(folder: folder, rules: .defaults, tagList: TagList(), cloudDrive: cloudDrive)
    }
}

extension Library {
    /// Throws where the settings are not there.
    fileprivate func restrictedTags(readingLogs: Bool) throws -> [TagPath] {
        guard isThere(try metadataURL(Self.settingsFile)) == true else {
            throw LibraryError.missing(file: Self.settingsFile)
        }
        let settings = try Settings(in: self)
        guard readingLogs else { return settings.restrictedTags }
        // Also what the logs ended: a record can still have it.
        return (settings.restrictedTags + settings.restrictedTags(after: try DeviceLogs(in: self))).distinct
    }
}
