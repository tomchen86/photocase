import Foundation
import PhotocaseCore

let usage = "usage: photocase --version"

switch Array(CommandLine.arguments.dropFirst()) {
case ["--version"]:
    print(Photocase.version)
case [], ["--help"]:
    print(usage)
default:
    FileHandle.standardError.write(Data((usage + "\n").utf8))
    exit(2)
}
