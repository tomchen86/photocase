// Makes a folder of photos for the manual checks in this folder: swift Tests/Manual/make-library.swift <folder> <count>
// The folder must not exist yet. It gets up to 100 folders of JPEG files that state when they were taken, over some
// years, with a number to recognize each fortieth of them by, and an animated GIF for each 300 photos.

import AppKit
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3, let count = Int(arguments[2]), count > 0 else {
    fatalError("usage: swift make-library.swift <folder that does not exist> <number of photos>")
}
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

let folders = max(1, min(100, count / 20))
for folder in 1...folders {
    try FileManager.default.createDirectory(
        at: root.appendingPathComponent(String(format: "相簿 %03d", folder)), withIntermediateDirectories: true)
}
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "UTC")!
let first = calendar.date(from: DateComponents(year: 2016, month: 1, day: 1, hour: 8))!
DispatchQueue.concurrentPerform(iterations: count) { index in
    let folder = root.appendingPathComponent(String(format: "相簿 %03d", index % folders + 1))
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
print("\(count) photos in \(folders) folders: \(root.path)")
