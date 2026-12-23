import Foundation
// session-file unpack <session.state> <document.json>   |   session-file pack <base session.state> <document.json> <new session.state>
let a = CommandLine.arguments, key = "com.paulbarrett.fourfold.document"
let kinds: [AnyClass] = [NSDictionary.self, NSArray.self, NSString.self, NSNumber.self, NSData.self, NSDate.self, NSNull.self]
func file(_ i: Int) -> URL { URL(fileURLWithPath: a[i]) }
var state = try NSKeyedUnarchiver.unarchivedObject(ofClasses: kinds, from: Data(contentsOf: file(2))) as! [String: Any]
if a[1] == "unpack" { try (state[key] as! Data).write(to: file(3)) }
else { state[key] = try Data(contentsOf: file(3)); try NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: false).write(to: file(4)) }
