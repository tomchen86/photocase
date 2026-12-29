import Foundation

/// The names that folders list, by what volumes compare of them.
final class ComparedNames {
    private let folders: PhotoFolders
    private var names: [String: [String: [String]]] = [:]

    init(_ folders: PhotoFolders) { self.folders = folders }

    /// The names in a folder that are the same as this one, or differ only in case or composition: this one first.
    func names(like name: String, in folder: String) -> [String] {
        guard let entries = folders.entries[folder] else { return [] }
        if names[folder] == nil { names[folder] = Dictionary(grouping: entries.keys, by: FileName.key) }
        let found = names[folder]?[FileName.key(name)] ?? []
        return found.filter { $0 == name } + found.filter { $0 != name }
    }

    /// A folder as it is written where it is there, and the rest of the path as it stands here. Nil where something else than
    /// a folder that can hold photos has one of the names.
    func folder(_ path: String) -> String? {
        // Also where that is gone: an undo would make it again, and nobody would see the photo there.
        if Library.isOfPrototype(path) { return nil }
        var folder = ""
        for name in path.split(separator: "/").map(String.init) {
            let found = names(like: name, in: folder).first
            if let found, let entry = folders.entries[folder]?[found] {
                guard case .folder = entry else { return nil }
            }
            folder = PhotoPath(folder: folder, filename: found ?? name).path
        }
        return folder
    }

    /// A file as it is written where it is, or nil where there is none.
    func file(at place: PhotoPath) -> PhotoPath? {
        guard let folder = folder(place.folder) else { return nil }
        return names(like: place.filename, in: folder).first { folders.files[folder]?[$0] != nil }
            .map { PhotoPath(folder: folder, filename: $0) }
    }
}

/// The names that a run gives to files (`docs/specs/organize/spec.md`).
enum FileName {
    /// What two names, or two paths, of files or folders have in common when they are the same: they may differ "in case or
    /// in how their characters are composed, on every volume".
    static func key(_ name: String) -> String {
        if name.utf8.allSatisfy({ $0 < 0x80 }) { return name.lowercased() }
        return name.precomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: nil)
            .precomposedStringWithCanonicalMapping
    }

    /// The name that a filename rule makes, without the extension: a rule's placeholders are filled in at once, so that
    /// nothing in a value is taken for one (ORGANIZE-7.1, ORGANIZE-8.1).
    static func name(
        by rule: String, date: String, keywords: String, original: String, unless nothingIsLeft: String
    ) -> String {
        var (name, rest) = ("", rule[...])
        while let start = rest.firstIndex(of: "{") {
            name += rest[..<start]
            rest = rest[start...]
            let values = [("{date}", date), ("{keywords}", keywords), ("{original}", original)]
            if let (placeholder, value) = values.first(where: { rest.hasPrefix($0.0) }) {
                name += value
                rest = rest.dropFirst(placeholder.count)
            } else {
                name.append(rest.removeFirst())
            }
        }
        return [name + rest, original].lazy.map(cleaned).first { !$0.isEmpty } ?? nothingIsLeft
    }

    /// The part of a name that a file can have.
    private static func cleaned(_ name: String) -> String {
        let forbidden = Set("\\/:*?\"<>|".unicodeScalars)
        var scalars = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            let isGap =
                forbidden.contains(scalar) || scalar.properties.generalCategory == .control
                || scalar.properties.isWhitespace
            guard isGap else {
                scalars.append(scalar)
                continue
            }
            if scalars.last != " " { scalars.append(" ") }
        }
        var (result, length) = ("", 0)
        for character in String(scalars).drop(while: { $0 == " " || $0 == "." }) {
            length += character.utf16.count
            guard length <= 200 else { break }
            result.append(character)
        }
        return result.last == " " ? String(result.dropLast()) : result
    }
}
