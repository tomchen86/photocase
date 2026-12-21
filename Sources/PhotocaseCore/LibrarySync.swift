import Foundation

extension Library {
    /// Brings the library up to date: joins the versions a cloud drive kept of a file, applies the logs to the
    /// records and to the restricted tags, lets records follow files that moved, and reads first records, in this
    /// order. Afterwards this library has the rules and the tag list that its files hold.
    @discardableResult
    public mutating func bringUpToDate() throws -> UpToDateReport {
        // Reconcile the drive's versions first, then replay, match missing files, and finally read XMP.
        // Deferred renames use the time of the original save. No step appends to a log.
        let logs = try DeviceLogs(in: self)
        let snapshot = try PhotoFolders(in: self)
        var report = UpToDateReport(unreadable: logs.unreadable + snapshot.unreadable)
        try mergeTagList(report: &report)
        try mergeSettings(report: &report)
        try mergeTemplates(report: &report)
        for folder in snapshot.ordered {
            let path = TagFile.path(in: folder.path)
            try mergeVersions(of: path, report: &report) { object in
                folder.tags.merge(try TagFile(json: object))
            } save: {
                try folder.tags.writeIfChanged(in: self, folder: folder.path)
            }
        }

        var settings = try Settings(in: self)
        if settings.replay(logs.restrictions) {
            try write(.object(settings.object), to: Self.settingsFile)
        }
        self = try Self.open(folder, as: device, cloudDrive: cloudDrive)
        snapshot.replay(logs)
        if var object = try readObject(Self.tagListFile) {
            let pending = try DeferredFollow.read(object)
            let remaining = try snapshot.finish(pending, in: self)
            if remaining.map(\.file) != pending.map(\.file) {
                try DeferredFollow.write(remaining, into: &object)
                try write(.object(object), to: Self.tagListFile)
                self = try Self.open(folder, as: device, cloudDrive: cloudDrive)
            }
        }
        report.notMoved = try snapshot.followFiles(in: self)
        snapshot.readFirstRecords(in: self)
        try snapshot.writeChanges(in: self)
        return report
    }

    private func mergeTagList(report: inout UpToDateReport) throws {
        guard let json = try readObject(Self.tagListFile) else { return }
        let current = try Self.parse(Self.tagListFile) { try TagList(json: json) }
        var merged = current
        try mergeVersions(of: Self.tagListFile, report: &report) { object in
            try merged.addMissing(from: TagList(json: object))
        } save: {
            if merged.root != current.root {
                try write(.object(merged.json(forTemplate: false)), to: Self.tagListFile)
            }
        }
    }

    private func mergeSettings(report: inout UpToDateReport) throws {
        let settings = try Settings(in: self)
        var restrictions = settings.rules.restrictedTags
        var seen = Set(restrictions.map(\.key))
        try mergeVersions(of: Self.settingsFile, report: &report) { object in
            let other = try Settings(json: object)
            for tag in other.rules.restrictedTags where seen.insert(tag.key).inserted {
                restrictions.append(tag)
            }
        } save: {
            if restrictions != settings.rules.restrictedTags {
                var object = settings.object
                OrganizingRules.writeRestrictedTags(restrictions, into: &object)
                try write(.object(object), to: Self.settingsFile)
            }
        }
    }

    private func mergeTemplates(report: inout UpToDateReport) throws {
        for name in try templateNames() {
            let path = Self.templateFile(name)
            do {
                _ = try template(named: name)
            } catch LibraryError.unreadable {
                report.unreadable.append(path)
                continue
            }
            try mergeVersions(of: path, report: &report) { object in
                _ = try Template(name: name, json: object)
            } save: {
            }
        }
    }

    /// Only remove versions accepted in full, after the merged contents have reached the file.
    private func mergeVersions(
        of path: String, report: inout UpToDateReport, take: (JSONObject) throws -> Void, save: () throws -> Void
    ) throws {
        let file = try metadataURL(path)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        var accepted: [FileVersion] = []
        for version in try cloudDrive.otherVersions(of: file) {
            do {
                try take(JSONObject(data: version.contents))
                accepted.append(version)
            } catch TagListError.nameTaken(let item) {
                if !report.tagListCollisions.contains(item) { report.tagListCollisions.append(item) }
            } catch {
                if !report.unreadable.contains(path) { report.unreadable.append(path) }
            }
        }
        guard !accepted.isEmpty else { return }
        try save()
        try cloudDrive.remove(accepted, of: file)
    }
}
