// Makes a folder of photos for the manual checks in this folder: swift Tests/Manual/make-library.swift <folder> <count>
// The folder must not exist yet. It gets up to 100 folders of JPEG files that state when they were taken, over some
// years, with a number to recognize each fortieth of them by, and an animated GIF for each 300 photos.
// With `tags` as a third argument it is a library already: each photo has one of 20 tags in four categories, every
// tenth also `分級|限制級`, which is restricted.
// With `folders` instead, the folder `漫畫` holds 1,400 folders, or half as many as there are photos: each with another
// number of photos and other dates, so that they have another order by name, by number, and by their newest photo, and
// every hundredth with a folder in it.

import AppKit
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3 || arguments.count == 4 && ["tags", "folders"].contains(arguments[3]),
    let count = Int(arguments[2]), count > 1
else {
    fatalError("usage: swift make-library.swift <folder that does not exist> <number of photos> [tags | folders]")
}
let isOfFolders = arguments.last == "folders"

let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
guard !FileManager.default.fileExists(atPath: root.path) else { fatalError("\(root.path) is there already") }

/// A picture of one colour with a number in the middle.
func picture(_ number: Int, of all: Int) -> CGImage {
    let size = CGSize(width: 640, height: number % 3 == 0 ? 853 : 480)
    let context = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSColor(hue: CGFloat(number) / CGFloat(all), saturation: 0.6, brightness: 0.8, alpha: 1).setFill()
    CGRect(origin: .zero, size: size).fill()
    let text = NSAttributedString(
        string: "\(number)", attributes: [.font: NSFont.boldSystemFont(ofSize: 240), .foregroundColor: NSColor.white])
    let box = text.size()
    text.draw(at: CGPoint(x: (size.width - box.width) / 2, y: (size.height - box.height) / 2))
    return context.makeImage()!
}

func file(_ type: UTType, _ pictures: [CGImage], _ properties: [CFString: Any]) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, pictures.count, nil)!
    for picture in pictures { CGImageDestinationAddImage(destination, picture, properties as CFDictionary) }
    guard CGImageDestinationFinalize(destination) else { fatalError("the system did not make a picture") }
    return data as Data
}

/// Only the date differs between the files with one number, so that it is put into the bytes of the first.
let noDate = "2000:01:01 00:00:00"
let photos = (1...40).map { number in
    file(
        .jpeg, [picture(number, of: 40)],
        [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: noDate]])
}
let places = photos.map { photo -> Range<Data.Index> in
    guard let place = photo.range(of: Data(noDate.utf8)) else { fatalError("a photo does not state its date") }
    return place
}
let animated = file(
    .gif, (1...8).map { picture($0, of: 8) },
    [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2]])

let folders = isOfFolders ? min(1_400, count / 2) : max(1, min(100, count / 20))

/// - Parameter folder: From 0.
func path(of folder: Int) -> String {
    guard isOfFolders else { return String(format: "相簿 %03d", folder + 1) }
    return String(format: "漫畫/作品 %04d", folder + 1) + (folder % 100 == 99 ? "/特典" : "")
}

/// Each has a photo at first. More of the others go into some than into others.
func folder(of index: Int) -> Int {
    guard isOfFolders else { return index % folders }
    let mixed = index * 7_919 % folders
    return index < folders ? index : mixed * mixed / folders * 611 % folders
}

for folder in 0..<folders {
    try FileManager.default.createDirectory(
        at: root.appendingPathComponent(path(of: folder)), withIntermediateDirectories: true)
}
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "UTC")!
let first = calendar.date(from: DateComponents(year: 2016, month: 1, day: 1, hour: 8))!
DispatchQueue.concurrentPerform(iterations: count) { index in
    let folder = root.appendingPathComponent(path(of: folder(of: index)))
    do {
        if index % 300 == 299 {
            return try animated.write(to: folder.appendingPathComponent(String(format: "IMG_%05d.gif", index + 1)))
        }
        let parts = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: first.addingTimeInterval(Double(index) * 10_800))
        let date = String(
            format: "%04d:%02d:%02d %02d:%02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!,
            parts.second!)
        var photo = photos[index % 40]
        photo.replaceSubrange(places[index % 40], with: Data(date.utf8))
        try photo.write(to: folder.appendingPathComponent(String(format: "IMG_%05d.jpg", index + 1)))
    } catch {
        fatalError("cannot write in \(folder.path): \(error)")
    }
}

if arguments.last == "tags" {
    func write(_ object: [String: Any], to path: String) throws {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]).write(to: file)
    }
    let names = [
        "地點": ["京都", "大阪", "東京", "台北", "台南"], "人物": ["家人", "同事", "小明", "小華", "阿美"],
        "作品": ["原神", "崩壞", "鳴潮", "明日方舟", "碧藍航線"], "類型": ["風景", "食物", "動物", "建築", "夜景"],
    ]
    let categories = names.keys.sorted()
    let tags = categories.flatMap { category in (names[category] ?? []).map { "\(category)|\($0)" } }
    let restricted = "分級|限制級"
    try write(["restrictedTags": [restricted]], to: "_photocase/settings.json")
    try write(
        [
            "categories": categories.map { ["name": $0, "tags": names[$0] ?? []] }
                + [["name": "分級", "tags": ["普遍級", "限制級"]]], "pinned": ["地點", "人物"],
        ],
        to: "_photocase/tag-list.json")
    for folder in 0..<folders {
        let records = stride(from: folder, to: count, by: folders).map { index in
            [
                "changed": "2026-01-01T00:00:00.000Z",
                "filename": String(format: index % 300 == 299 ? "IMG_%05d.gif" : "IMG_%05d.jpg", index + 1),
                "tags": [tags[index % tags.count]] + (index % 10 == 0 ? [restricted] : []),
            ] as [String: Any]
        }
        try write(["records": records], to: String(format: "相簿 %03d/_photocase.json", folder + 1))
    }
}
print("\(count) photos in \(folders) folders: \(root.path)")
