import Foundation
import PhotocaseCore

/// The ffmpeg that is found by the `PATH` (ORGANIZE-26.1).
struct FFmpeg: VideoConverter {
    private let program: URL

    /// Nil where there is none.
    init?() {
        let folders = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
        let places = folders.map {
            URL(fileURLWithPath: String($0), isDirectory: true).appendingPathComponent("ffmpeg")
        }
        guard let program = places.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) else {
            return nil
        }
        self.program = program
    }

    func codecs(of video: URL) async throws -> VideoCodecs {
        // Without a file to write it ends with an error, once it has said what is in this one.
        let lines = try run(["-i", video.path]).text.split(whereSeparator: \.isNewline)
        func first(_ stream: Regex<(Substring, Substring, Substring?)>) -> (Substring, Substring, Substring?)? {
            lines.lazy.filter { !$0.contains("(attached pic)") }.compactMap { $0.prefixMatch(of: stream)?.output }.first
        }
        guard let picture = first(/\s*Stream #0:\d\S*: Video: (\w+)[^,]*(?:, (\w+))?/) else { throw Failure() }
        let sound = first(/\s*Stream #0:\d\S*: Audio: (\w+)[^,]*(?:, (\w+))?/)
        return VideoCodecs(
            picture: String(picture.1), pixelFormat: picture.2.map(String.init) ?? "",
            sound: sound.map { String($0.1) })
    }

    func convert(_ video: URL, to copy: URL, making conversion: VideoConversion) async throws {
        var arguments = ["-loglevel", "error", "-i", video.path, "-map", "0:V:0", "-map", "0:a:0?"]
        if conversion == .picture {
            // H.264 in 4:2:0 has only sides of even length.
            arguments += [
                "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
            ]
        } else {
            arguments += ["-c:v", "copy"]
            // The system plays no HEVC under another tag.
            if try await codecs(of: video).picture == "hevc" { arguments += ["-tag:v", "hvc1"] }
        }
        arguments += ["-c:a", conversion == .container ? "copy" : "aac", "-movflags", "+faststart", copy.path]
        guard try run(arguments).status == 0 else { throw Failure() }
    }

    private struct Failure: Error {}

    private func run(_ arguments: [String]) throws -> (status: Int32, text: String) {
        let process = Process()
        process.executableURL = program
        process.arguments = ["-nostdin", "-hide_banner"] + arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        // To the end first: a full pipe would keep the program from ending.
        let text = String(decoding: try errors.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, text)
    }
}
