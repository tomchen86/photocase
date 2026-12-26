// Gives the photos of a folder tags, titles, and ratings, for the manual checks in this folder, and makes it a library:
// swift Tests/Manual/tag-library.swift <folder that make-library.swift made>
// What a photo gets comes from the number in its name, so that a check can tell how many there have to be:
//   every 2nd has the tag 地點|京都, every 3rd 主題|夜景, every 50th 類型|漫畫, and every 100th, from 7 on, 分級|限制級,
//   which is restricted; every 5th has one of 200 characters, such as 角色|作品 03|角色 042;
//   every 4th has the title 海邊 with its number, and the rating is the rest of its number divided by 6.

import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 2 else { fatalError("usage: swift tag-library.swift <folder that make-library.swift made>") }
let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
let own = root.appendingPathComponent("_photocase", isDirectory: true)
let files = FileManager.default
guard !files.fileExists(atPath: own.path) else { fatalError("\(root.path) is a library already") }

func write(_ object: [String: Any], to file: URL) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]).write(to: file)
}

func character(_ number: Int) -> (work: String, name: String) {
    (String(format: "作品 %02d", number % 20 + 1), String(format: "角色 %03d", number + 1))
}

func record(_ file: URL, _ number: Int) throws -> [String: Any] {
    var tags: [String] = []
    if number % 2 == 0 { tags.append("地點|京都") }
    if number % 3 == 0 { tags.append("主題|夜景") }
    if number % 50 == 0 { tags.append("類型|漫畫") }
    if number % 100 == 7 { tags.append("分級|限制級") }
    if number % 5 == 0 {
        let character = character(number / 5 % 200)
        tags.append("角色|\(character.work)|\(character.name)")
    }
    var record: [String: Any] = ["filename": file.lastPathComponent, "tags": tags]
    record["size"] = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
    if number % 4 == 0 { record["title"] = "海邊 \(number)" }
    if number % 6 > 0 { record["rating"] = number % 6 }
    return record
}

var count = 0
for folder in try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
where folder.lastPathComponent.hasPrefix("相簿 ") {
    let photos = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
    let records = try photos.compactMap { photo -> [String: Any]? in
        guard let number = Int(photo.deletingPathExtension().lastPathComponent.dropFirst(4)) else { return nil }
        return try record(photo, number)
    }
    try write(["records": records], to: folder.appendingPathComponent("_photocase.json"))
    count += records.count
}
guard count > 0 else { fatalError("\(root.path) has no photos of make-library.swift") }

try files.createDirectory(at: own, withIntermediateDirectories: false)
let works = Dictionary(grouping: (0..<200).map(character), by: \.work).sorted { $0.key < $1.key }
let categories: [[String: Any]] = [
    ["name": "角色", "categories": works.map { ["name": $0.key, "tags": $0.value.map(\.name)] }],
    ["name": "地點", "tags": ["京都", "大阪"]], ["name": "主題", "tags": ["夜景"]], ["name": "類型", "tags": ["漫畫"]],
    ["name": "分級", "tags": ["限制級"]],
]
try write(["categories": categories], to: own.appendingPathComponent("tag-list.json"))
try write(["restrictedTags": ["分級|限制級"]], to: own.appendingPathComponent("settings.json"))
print("\(count) photos with records: \(root.path)")
