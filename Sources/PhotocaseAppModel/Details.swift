import Foundation
import PhotocaseCore

// What the details of the open photo say (VIEWER-8.1), and the day above it (VIEWER-35.1).

extension AppModel {
    func details(of item: PhotoItem) -> [DetailRow] {
        [title(of: item), description(of: item), date(of: item), rating(of: item), tags(of: item), source(of: item)]
            .compactMap(\.self) + fileDetails(of: item)
    }

    // MARK: What a person recorded

    private func title(of item: PhotoItem) -> DetailRow {
        recorded(.title, text("標題"), of: item, without: text("沒有標題")) { $0.title }
    }

    private func description(of item: PhotoItem) -> DetailRow {
        recorded(.description, text("描述"), of: item, without: text("沒有描述")) { $0.description }
    }

    private func rating(of item: PhotoItem) -> DetailRow {
        recorded(.rating, text("星等"), of: item, without: text("沒有評分")) { $0.rating > 0 ? String($0.rating) : "" }
    }

    private func tags(of item: PhotoItem) -> DetailRow {
        var row = recorded(.tags, text("標籤"), of: item, without: text("還沒有標籤")) {
            $0.tags.map(\.title).joined(separator: "、")
        }
        let (tags, recorded) = (values(of: item).tags, TagSet(item.record.values.tags))
        // Of a tag that a refresh gave the photo and that is hidden, there is no line. One that the person just made has
        // none yet.
        row.places = tags.compactMap { link(to: .tag($0)) ?? (recorded.contains($0) ? nil : newRow($0)) }
        return row
    }

    private func newRow(_ tag: TagPath) -> PlaceRow {
        PlaceRow(
            place: .tag(tag), title: tag.shownName, detail: Place.tag(tag).pathAbove, count: nil, symbol: "tag",
            color: shown?.row(of: .tag(TagPath(names: Array(tag.names.prefix(1)))))?.color,
            help: text("顯示有「\(tag.title)」的照片"))
    }

    private func source(of item: PhotoItem) -> DetailRow {
        var row = recorded(.source, text("來源"), of: item, without: text("沒有來源")) { $0.source }
        // The field has all of it (EDITING-1.1).
        if !row.isEmpty, typing?.field != .source, let address = Self.webAddress(row.text) {
            (row.text, row.whole, row.address) = (address.host(percentEncoded: false) ?? row.text, row.text, address)
        }
        return row
    }

    /// - Parameter without: What stands there when `value` is empty.
    private func recorded(
        _ kind: DetailRow.Kind, _ name: String, of item: PhotoItem, without: String, _ value: (RecordValues) -> String
    ) -> DetailRow {
        let isTyped = typing.map { $0.field != .tag && $0.field.line == kind } ?? false
        // Of a record that is not known, there is only what the person changed since (EDITING-9.1).
        let isUnknown = item.record == .unreadable && !isTyped && !isChanged(kind, of: item.photo)
        let text = if isTyped { typing?.text ?? "" } else { isUnknown ? "" : value(values(of: item)) }
        let missing = isUnknown ? PhotocaseAppModel.text("現在讀不到") : without
        return DetailRow(kind: kind, name: name, text: text.isEmpty ? missing : text, isEmpty: text.isEmpty)
    }

    private func isChanged(_ line: DetailRow.Kind, of photo: PhotoPath) -> Bool {
        open?.changes.all.contains { $0.photo == photo && $0.change.line == line } ?? false
    }

    /// Nil for a text that only looks like an address, or that would open something else than a web page.
    private static func webAddress(_ source: String) -> URL? {
        guard !source.contains(where: \.isWhitespace), let url = URL(string: source),
            ["http", "https"].contains(url.scheme?.lowercased()), url.host()?.isEmpty == false
        else { return nil }
        return url
    }

    /// The line that leads to a place, without what is inside it.
    private func link(to place: Place) -> PlaceRow? {
        shown?.row(of: place)?.alone
    }

    // MARK: What the file says

    private func date(of item: PhotoItem) -> DetailRow? {
        guard let taken = item.taken else { return nil }
        let when = taken.time.text(in: surroundings.locale)
        return DetailRow(
            kind: .date, name: text("日期"), text: taken.source == .file ? text("\(when)（檔案的修改時間）") : when)
    }

    /// The day under which the grid has it, with its time as the details say it.
    func day(of item: PhotoItem) -> PhotoDay {
        guard let taken = item.taken else { return PhotoDay(day: text("沒有拍攝時間")) }
        // The years of the photos are those of this calendar, whichever one the device is set to.
        let year = Calendar(identifier: .gregorian).component(.year, from: surroundings.now())
        return PhotoDay(
            day: taken.time.day(withYear: taken.time.year != year),
            time: taken.source == .file ? text("檔案的修改時間") : taken.time.time(in: surroundings.locale))
    }

    private func fileDetails(of item: PhotoItem) -> [DetailRow] {
        let place = Place(folderOf: item.photo)
        let folder = item.photo.folder.isEmpty ? text("照片庫") : item.photo.folder
        // The line of a folder is among those of the sidebar, and not that of Unfiled.
        let row = link(to: place) ?? shown?.library.first { $0.place == place }
        var rows = [
            DetailRow(kind: .folder, name: text("資料夾"), text: folder, places: [row].compactMap(\.self)),
            DetailRow(kind: .filename, name: text("檔名"), text: item.photo.filename),
            DetailRow(kind: .size, name: text("大小"), text: sizeText(of: item)),
        ]
        if let width = item.width, let height = item.height {
            rows.append(DetailRow(kind: .dimensions, name: text("尺寸"), text: "\(width) × \(height)"))
        }
        if let duration = item.duration, duration.isFinite {
            rows.append(DetailRow(kind: .duration, name: text("長度"), text: Self.length(ofSeconds: duration)))
        }
        if let camera = item.camera { rows.append(DetailRow(kind: .camera, name: text("相機"), text: camera)) }
        return rows
    }

    /// As the Finder writes it.
    func sizeText(of item: PhotoItem) -> String {
        Int64(item.size).formatted(.byteCount(style: .file).locale(surroundings.locale))
    }

    /// Such as `0:01`, or `1:02:03`.
    private static func length(ofSeconds seconds: Double) -> String {
        // A damaged file can say anything.
        let duration = Duration.seconds(min(max(seconds, 0), 1e6))
        return duration.formatted(.time(pattern: duration < .seconds(3600) ? .minuteSecond : .hourMinuteSecond))
    }
}

extension LocalTime {
    /// The day and the time, such as `2026年8月14日 下午11:30`, wherever the device is.
    fileprivate func text(in locale: Locale) -> String {
        [day(withYear: true), time(in: locale)].compactMap(\.self).joined(separator: " ")
    }

    fileprivate func day(withYear: Bool) -> String {
        let (month, day) = (String(month), String(day))
        return withYear
            ? PhotocaseAppModel.text("\(String(year))年\(month)月\(day)日") : PhotocaseAppModel.text("\(month)月\(day)日")
    }

    /// Nil for one that no clock has.
    fileprivate func time(in locale: Locale) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(hour: hour, minute: minute))?
            .formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: .gmt))
    }
}
