import Foundation
import XCTest
@testable import Runner

final class RunnerTests: XCTestCase {
  func testWidgetSnapshotRequiresMatchingSignedInAccount() throws {
    let suite = "booklynn.widget.test." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = "widget_snapshot_reader"
    let encoded = """
      {"kind":"reader","accountId":"A","schemaVersion":2,"data":{"page":17}}
      """
    defaults.set(encoded, forKey: key)
    XCTAssertNil(BooklynnWidgetGroup.snapshotPayload(kind: "reader", defaults: defaults))
    defaults.set(true, forKey: "signed_in")
    defaults.set("B", forKey: "widget_account_id")
    XCTAssertNil(BooklynnWidgetGroup.snapshotPayload(kind: "reader", defaults: defaults))
    defaults.set("A", forKey: "widget_account_id")
    let data = try XCTUnwrap(BooklynnWidgetGroup.snapshotPayload(kind: "reader", defaults: defaults))
    XCTAssertEqual(data["page"] as? Int, 17)
    for bad in ["{", "{}", encoded.replacingOccurrences(of: "reader", with: "voice"),
                encoded.replacingOccurrences(of: ":2,", with: ":99,")] {
      defaults.set(bad, forKey: key)
      XCTAssertNil(BooklynnWidgetGroup.snapshotPayload(kind: "reader", defaults: defaults))
    }
  }
}
