//  HocketDecodeTests.swift — HOCKET REMOVED (2026-12-11): the engine path, its displays and its tests are gone. What remains is the
//  document field's decode and the strip at load (`normalizeHocketAtLoad`), so a session or preset saved while HOCKET existed still opens.
//  (Replaces HocketModelTests, whose rule-semantics tests had nothing left to test.)

import XCTest

final class HocketDecodeTests: XCTestCase {

    /// Decode a document whose `hocketRules` key holds raw JSON.
    private func decode(rulesJSON: String, keyRoot: Int = 0) throws -> PluginState {
        var doc = PluginState(machines: [], scenes: [SceneState.empty()]); doc.euclideousKeyRoot = keyRoot
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as! [String: Any]
        obj["hocketRules"] = try JSONSerialization.jsonObject(with: Data(rulesJSON.utf8), options: .fragmentsAllowed)
        return try JSONDecoder().decode(PluginState.self, from: JSONSerialization.data(withJSONObject: obj))
    }

    func testANewDocumentHasNoRulesAndEncodesNoKey() throws {
        let doc = PluginState.makeInit()
        XCTAssertNil(doc.hocketRules)
        let obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as! [String: Any]
        XCTAssertNil(obj["hocketRules"])
    }

    func testAnOldDocumentWithRulesOpensAndTheLoadStripsThem() throws {
        var doc = try decode(rulesJSON: #"[{"mode":"PASS","main":[1,3],"alt":[2],"unit":"BARS"},{"main":[5],"on":false}]"#, keyRoot: 5)
        XCTAssertEqual(doc.hocketRulesResolved.count, 2, "the old field still decodes")
        XCTAssertEqual(doc.euclideousKeyRoot, 5, "the rest of the document loads as it was")
        doc.normalizeHocketAtLoad()
        XCTAssertNil(doc.hocketRules)
        let obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(doc)) as! [String: Any]
        XCTAssertNil(obj["hocketRules"], "a stripped document never re-saves its rules")
    }

    func testAnUnreadableFieldDecodesToNoRulesInsteadOfFailingTheLoad() throws {
        for junk in ["5", #""x""#, #"{"a":1}"#, "null", "[]"] {
            XCTAssertEqual(try decode(rulesJSON: junk).hocketRulesResolved, [], junk)
        }
    }
}
