import Foundation
import MadeUpHistory

// Writes an invented Timeline export: makehistory <days> <iphone|android|monthly|records> <file>
let words = CommandLine.arguments
guard words.count == 4, let days = Int(words[1]) else { fatalError("makehistory <days> <iphone|android|monthly|records> <file>") }
let life = MadeUpHistory(days: days)
let file = switch words[2] {
case "android": life.androidFile()
case "monthly": life.monthlyFile()
case "records": life.recordsFile()
default: life.iPhoneFile()
}
try file.write(to: URL(fileURLWithPath: words[3]))
print("\(words[3]): \(file.count / 1000) kB, \(life.stays.count) stays, \(life.moves.count) movements")
