import Foundation

let answer = await Tool().answer(to: Array(CommandLine.arguments.dropFirst()))
answer.print()
exit(answer.end.rawValue)
