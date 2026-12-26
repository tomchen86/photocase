import Foundation
import Testing

/// The built command-line tool, run as a person runs it, with a home folder of its own: neither the libraries nor the
/// caches of whoever runs the tests are touched.
struct Tool {
    /// What a command printed, and how it ended.
    struct Result {
        var status: Int32
        var output: String
        var errors: String

        /// The object that the standard output holds, or nil where it holds anything else.
        var json: [String: Any]? {
            (try? JSONSerialization.jsonObject(with: Data(output.utf8))) as? [String: Any]
        }

        /// Everything that was printed.
        var text: String { output + errors }

        /// The first identifier of a change that was printed, or nil.
        var identifier: String? {
            text.firstMatch(of: /[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/).map { String($0.output.0) }
        }
    }

    let home: TestFolder

    init() throws {
        home = try TestFolder()
    }

    /// Where the tool keeps its own data, from the home folder.
    static let support = "Library/Application Support/photocase"
    static let caches = "Library/Caches/photocase"

    /// The tool is built beside the bundle of the tests.
    private static let executable: URL? = {
        var folder = Bundle.module.bundleURL
        while folder.path != "/" {
            folder.deleteLastPathComponent()
            let tool = folder.appendingPathComponent("photocase")
            let isFile = (try? tool.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
            if isFile, FileManager.default.isExecutableFile(atPath: tool.path) { return tool }
        }
        return nil
    }()

    /// Runs a command and waits for it. `library` is given with `--library`. `directory` is where the command is run, the
    /// home folder unless another is named.
    @discardableResult
    func run(
        _ arguments: [String], in library: TestFolder? = nil, from directory: TestFolder? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> Result {
        let printed = try TestFolder()
        for name in ["output", "errors"] { try printed.write("", to: name) }
        let process = Process()
        let executable: URL = try #require(Self.executable, "the tool is not built")
        process.executableURL = executable
        process.arguments = arguments + (library.map { ["--library", $0.url.path] } ?? [])
        // Both, since the system's own functions ask for one or the other. No ffmpeg is in these folders.
        process.environment = [
            "HOME": home.url.path, "CFFIXED_USER_HOME": home.url.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        ]
        process.currentDirectoryURL = (directory ?? home).url
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = try FileHandle(forWritingTo: printed.url.appendingPathComponent("output"))
        process.standardError = try FileHandle(forWritingTo: printed.url.appendingPathComponent("errors"))
        try process.run()
        process.waitUntilExit()
        // A crash is no answer of the tool, and neither is a system that ended it.
        try #require(
            process.terminationReason == .exit, "signal \(process.terminationStatus) ended the tool",
            sourceLocation: sourceLocation)
        return Result(
            status: process.terminationStatus, output: printed.text("output") ?? "",
            errors: printed.text("errors") ?? "")
    }

    /// Writes a plan of its own beside the tool's data, and returns its path.
    func plan(_ items: [[String: Any]]) throws -> String {
        let name = "plan-\(UUID().uuidString).json"
        try home.write(jsonText(["items": items]), to: name)
        return home.url.appendingPathComponent(name).path
    }
}

extension TestFolder {
    /// Gives the folder what the tool takes a library by: settings and a tag list, which state nothing yet.
    func makeEmptyLibrary() throws {
        for file in [settingsFile, tagListFile] { try write("{}", to: file) }
    }
}

/// Whether a text has Chinese characters.
func isChinese(_ text: String) -> Bool {
    text.contains(/\p{Han}/)
}
