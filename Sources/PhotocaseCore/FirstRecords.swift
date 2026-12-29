import Foundation
import Synchronization

extension UpToDateRecords {
    /// Adds to `changes` the first record of each photo that has none once they are made. The library already has the rules
    /// that this update writes, and in them still the restricted tags that the logs `ended`; `tagList` is the one that it
    /// writes.
    mutating func readFirstRecords(
        in library: Library, ended: [TagPath], tagList: TagList, files: inout KnownFiles,
        into changes: inout RecordChanges
    ) {
        let listed = Dictionary(grouping: tagList.tags) { $0.key.last }
        // Of those with one name the last counts: one that stays restricted, and the newest name of a tag.
        let tags = library.rules.restrictedTags
        let staying = tags.without(ended)
        let restricted = Dictionary((tags + staying).map { ($0.key.last, $0) }) { $1 }
        let areHidden = TagSet(staying)
        let unread = Set(which.unread.map { which.stated.files[$0].place })
        let photos = placesWithoutRecord(after: changes)
        for (photo, carried) in zip(photos, library.carried(by: photos, in: folders, files)) {
            for place in carried.nothing { files[place]?.known.carriesNothing = true }
            guard let xmp = carried.values, !hasLeftItsRecord(photo, after: changes, in: library, files)
            else { continue }
            if unread.contains(photo) {
                unreadWithoutRecord.insert(photo)
                continue
            }
            var values = xmp
            values.tags =
                values.tags.map { path in
                    guard path.names.count == 1 else { return path }
                    guard let tags = listed[path.key.last] else { return restricted[path.key.last] ?? path }
                    return tags.count == 1 || tags.allSatisfy(areHidden.covers) ? tags[0] : path
                }.distinct
            if let change = firstRecord(values, at: photo, after: changes) { changes.add([change]) }
        }
    }

    /// Whether the folders list a photo at another place too, where it has its record, or only its heart, and it is no longer
    /// there: somebody moved it meanwhile. The next update finds it only here, and a first record would keep its own from it
    /// then.
    private func hasLeftItsRecord(
        _ photo: PhotoPath, after changes: RecordChanges, in library: Library, _ files: KnownFiles
    ) -> Bool {
        guard let stamp = files[photo]?.stamp else { return false }
        return which.places(ofPhotosFitting: stamp).contains { other in
            other != photo
                && record(at: other, after: changes).map { !$0.isNone || $0.record.values.isFavorite } == true
                && FileStamp(of: library.folder.appendingPathComponent(other.path)) != files[other]?.stamp
        }
    }
}

/// What a look into a photo and its `.xmp` files found.
private struct Carried {
    var values: RecordValues?
    /// The files that carry nothing.
    var nothing: [PhotoPath] = []
}

/// The files that were opened for a first record and carry nothing, as they were then. All copies of a library value share
/// this, so that the refresh after the update at its opening, or one that starts over, does not open them all once more.
final class CarryingNothing: Sendable {
    private let files = Mutex<[PhotoPath: FileStamp]>([:])

    func add(_ file: PhotoPath, _ stamp: FileStamp) { files.withLock { $0[file] = stamp } }
    func has(_ file: PhotoPath, _ stamp: FileStamp) -> Bool { files.withLock { $0[file] == stamp } }
}

extension Library {
    /// What each of these photos carries. Of a new library that is every one, and to open them takes most of the time that an
    /// update needs, so several are opened at once, but not where a file is not mapped: on a share, or on a drive that can be
    /// taken away, the system reads all of it into memory, and a video can have gigabytes.
    fileprivate func carried(by photos: [PhotoPath], in folders: PhotoFolders, _ files: KnownFiles) -> [Carried] {
        let sidecars = photos.map { folders.folders[$0.folder]?.sidecars(of: $0.filename) ?? [] }
        let volume = try? folder.resourceValues(
            forKeys: [.volumeIsLocalKey, .volumeIsRemovableKey, .volumeIsEjectableKey])
        let isMapped =
            volume?.volumeIsLocal != false && volume?.volumeIsRemovable != true && volume?.volumeIsEjectable != true
        let atOnce = isMapped ? photos.count : 1
        var found = [Carried](repeating: Carried(), count: photos.count)
        found.withUnsafeMutableBufferPointer { found in
            // Each writes only its own.
            nonisolated(unsafe) let found = found
            DispatchQueue.concurrentPerform(iterations: atOnce) { first in
                for index in stride(from: first, to: photos.count, by: atOnce) {
                    found[index] = carried(
                        by: photos[index].filename, sidecars: sidecars[index], in: photos[index].folder, files)
                }
            }
        }
        return found
    }

    /// What the first of the `.xmp` files that carries anything holds, or else the photo itself. The drive fetches an `.xmp`
    /// file, and never a photo: check whether that is here before even opening it (RECORDS-32.2). One that cannot be read
    /// now means wait, unless it is known to carry nothing. So does one that is no longer the file that was listed: what it
    /// holds would be recorded for another one.
    private func carried(by photo: String, sidecars: [String], in folder: String, _ files: KnownFiles) -> Carried {
        var nothing: [PhotoPath] = []
        func isAsListed(_ name: String) -> Bool {
            let path = PhotoPath(folder: folder, filename: name)
            return files[path]?.stamp == FileStamp(of: self.folder.appendingPathComponent(path.path))
        }
        for name in sidecars + [photo] {
            let path = PhotoPath(folder: folder, filename: name)
            if let file = files[path], file.known.carriesNothing == true || carryingNothing.has(path, file.stamp) {
                nothing.append(path)
                continue
            }
            let file = self.folder.appendingPathComponent(path.path)
            func contents() throws -> Data? {
                if cloudDrive.isDownloaded(file) { return try Data(contentsOf: file, options: .mappedIfSafe) }
                return name == photo ? nil : try Coordination.access(file, reading: []) { try Data(contentsOf: $0) }
            }
            guard let data = try? contents() else { return Carried(nothing: nothing) }
            // A container that is broken carries nothing, however often it is read.
            let packet = name == photo ? (try? EmbeddedXMP.packet(in: data)) ?? nil : data
            let values = packet.flatMap(XMPReader.read)
            // After it was read, since it can be replaced until then. So can an `.xmp` file that was known to carry nothing.
            guard isAsListed(name), values == nil || (sidecars + [photo]).allSatisfy(isAsListed) else {
                return Carried(nothing: nothing)
            }
            if let values { return Carried(values: values, nothing: nothing) }
            if let stamp = files[path]?.stamp { carryingNothing.add(path, stamp) }
            nothing.append(path)
        }
        return Carried(nothing: nothing)
    }
}

/// The RDF properties used for a first record. A property can be an attribute on rdf:Description,
/// a simple element, or a container of rdf:li elements. Read namespace URIs independently of prefixes.
private final class XMPReader: NSObject, XMLParserDelegate {
    private static let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    private enum Property {
        case title, description, source, rating, path, subject

        init?(_ name: String, in namespace: String?) {
            switch (namespace, name) {
            case ("http://purl.org/dc/elements/1.1/", "title"): self = .title
            case ("http://purl.org/dc/elements/1.1/", "description"): self = .description
            case ("http://purl.org/dc/elements/1.1/", "source"): self = .source
            case ("http://purl.org/dc/elements/1.1/", "subject"): self = .subject
            case ("http://ns.adobe.com/lightroom/1.0/", "hierarchicalSubject"): self = .path
            case ("http://ns.adobe.com/xap/1.0/", "Rating"): self = .rating
            default: return nil
            }
        }
    }

    private var namespaces: [String: [String]] = [:]
    private var elements: [(property: Property?, text: String, preferred: Bool)] = []
    private var rdfDepth: Int?
    private var descriptionDepth: Int?
    private var fields: [Property: [String]] = [:]

    static func read(_ data: Data) -> RecordValues? {
        guard let end = data.lastIndex(where: { $0 != 0 }) else { return nil }
        let parser = XMLParser(data: data[...end])
        let reader = XMPReader()
        parser.delegate = reader
        parser.shouldProcessNamespaces = true
        parser.shouldReportNamespacePrefixes = true
        parser.externalEntityResolvingPolicy = .never
        guard parser.parse() else { return nil }
        let values = reader.values
        return values == RecordValues() ? nil : values
    }

    private var values: RecordValues {
        func path(_ text: String) -> TagPath? {
            let names = TagPath(text).names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return names.isEmpty ? nil : TagPath(names: names)
        }
        let paths = (fields[.path] ?? []).compactMap(path)
        let covered = Set(paths.flatMap(\.key))
        let subjects = (fields[.subject] ?? []).filter { !covered.contains(Names.key($0)) }.compactMap(path)
        let rating = Double(fields[.rating]?.first ?? "") ?? 0
        return RecordValues(
            tags: paths + subjects,
            title: fields[.title]?.first ?? "",
            description: fields[.description]?.first ?? "",
            rating: rating.isFinite ? Int(min(5, max(0, rating))) : 0,
            source: fields[.source]?.first ?? "")
    }

    private func add(_ text: String, to property: Property, preferred: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if preferred {
            fields[property, default: []].insert(trimmed, at: 0)
        } else {
            fields[property, default: []].append(trimmed)
        }
    }

    func parser(_ parser: XMLParser, didStartMappingPrefix prefix: String, toURI namespaceURI: String) {
        namespaces[prefix, default: []].append(namespaceURI)
    }

    func parser(_ parser: XMLParser, didEndMappingPrefix prefix: String) {
        _ = namespaces[prefix]?.popLast()
    }

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String]
    ) {
        let depth = elements.count
        var property: Property?
        if namespaceURI == Self.rdf, name == "RDF", rdfDepth == nil, depth <= 1 {
            rdfDepth = depth
        } else if namespaceURI == Self.rdf, name == "Description", rdfDepth == depth - 1 {
            descriptionDepth = depth
            for (key, value) in attributes {
                let parts = key.split(separator: ":", maxSplits: 1)
                guard parts.count == 2, let uri = namespaces[String(parts[0])]?.last,
                    let field = Property(String(parts[1]), in: uri)
                else { continue }
                add(value, to: field)
            }
        } else if descriptionDepth == depth - 1 {
            property = Property(name, in: namespaceURI)
        } else if namespaceURI == Self.rdf, name == "li", descriptionDepth == depth - 3 {
            property = elements[elements.count - 2].property
        }
        elements.append((property, "", attributes["xml:lang"] == "x-default"))
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard elements.last?.property != nil else { return }
        elements[elements.count - 1].text += string
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        self.parser(parser, foundCharacters: String(decoding: data, as: UTF8.self))
    }

    func parser(
        _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
    ) {
        guard let element = elements.popLast() else { return }
        if elements.count == descriptionDepth { descriptionDepth = nil }
        if elements.count == rdfDepth { rdfDepth = nil }
        guard let property = element.property else { return }
        add(element.text, to: property, preferred: element.preferred)
    }
}
