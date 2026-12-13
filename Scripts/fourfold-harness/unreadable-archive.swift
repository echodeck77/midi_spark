// Helper for unreadable-test.sh — the standalone app's session file is an NSKeyedArchiver dictionary with the document blob under one key.
//   make <out> <payload-file>   write a session file whose document blob is the payload's bytes
//   read <in>                   print the document blob as text ("NOT AN ARCHIVE" / "NO DOCUMENT" when there is none)
import Foundation
let key = "com.paulbarrett.fourfold.document"
let a = CommandLine.arguments
if a.count == 4, a[1] == "make" {
    let payload = try Data(contentsOf: URL(fileURLWithPath: a[3]))
    let data = try NSKeyedArchiver.archivedData(withRootObject: [key: payload] as NSDictionary, requiringSecureCoding: false)
    try data.write(to: URL(fileURLWithPath: a[2]))
} else if a.count == 3, a[1] == "read" {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: a[2])),
          let d = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSDictionary.self, NSArray.self, NSString.self, NSNumber.self, NSData.self, NSDate.self, NSNull.self], from: data) as? [String: Any]
    else { print("NOT AN ARCHIVE"); exit(0) }
    guard let doc = d[key] as? Data else { print("NO DOCUMENT"); exit(0) }
    print(String(decoding: doc.prefix(200), as: UTF8.self))
} else { print("usage: make <out> <payload> | read <in>"); exit(2) }
