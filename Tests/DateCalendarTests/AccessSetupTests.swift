// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import XCTest
@testable import DateCalendar

final class AccessSetupTests: XCTestCase {
    @MainActor func testApplicationDrag() throws {
        let url = URL(fileURLWithPath: "/Applications/My Apps/DateCalendar.app", isDirectory: true)
        let writer = try XCTUnwrap(BundleDragView.writer(for: url))
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        XCTAssertTrue(pasteboard.writeObjects([writer]))
        XCTAssertEqual(pasteboard.string(forType: .fileURL), url.absoluteString)
        XCTAssertNil(BundleDragView.writer(for: url.appendingPathComponent("Contents/MacOS/DateCalendar")))
        XCTAssertNil(BundleDragView.writer(for: URL(string: "https://example.org/DateCalendar.app")!))
        XCTAssertTrue(BundleDragView().acceptsFirstMouse(for: nil))
    }
}

extension AccessSetupTests {
    @MainActor func testGuideFollowsSettings() {
        let visible = CGRect(x: -1600, y: 80, width: 1600, height: 1000)
        var window = CGRect(x: -1300, y: 240, width: 740, height: 800)
        let guide = CGRect(origin: AccessStrip.origin(window: window, visible: visible), size: AccessStrip.size)
        XCTAssertEqual(guide.maxY, window.minY - 6)
        XCTAssertEqual(guide.midX, window.midX)
        window.origin.x += 90
        XCTAssertEqual(AccessStrip.origin(window: window, visible: visible).x, guide.minX + 90)
        window.origin.y = visible.minY
        let inset = CGRect(origin: AccessStrip.origin(window: window, visible: visible), size: AccessStrip.size)
        XCTAssertEqual(inset.minY, window.minY + 6)
        XCTAssertTrue(window.contains(inset))
        window.origin.x = -1900
        XCTAssertEqual(AccessStrip.origin(window: window, visible: visible).x, visible.minX)
    }
}

extension AccessSetupTests {
    func testGuideTarget() {
        var session = AccessSession()
        let now = session.started
        XCTAssertEqual(session.update(id: 1, title: "개인정보 보호 및 보안", now: now), .wait)
        XCTAssertEqual(session.update(id: 1, title: nil, now: now + 1), .wait)
        XCTAssertEqual(session.update(id: 2, title: "기기 제어 및 데이터 접근", now: now + 2), .show)
        var changed = session
        XCTAssertEqual(changed.update(id: 3, title: "기기 제어 및 데이터 접근", now: now + 3), .end)
        for title in [nil, " ", "개인정보 보호 및 보안", "카메라", "일반"] {
            var copy = session
            XCTAssertEqual(copy.update(id: 2, title: title, now: now + 3), .end)
        }
    }

    func testRedactedSetup() {
        // (2.001 + 30) - 2.001 rounds below 30 on a newly booted runner.
        var session = AccessSession(started: 2.001)
        let now = session.started
        XCTAssertEqual(session.update(id: 5, title: nil, now: now), .wait)
        XCTAssertEqual(session.update(id: 5, title: "", now: now + 1), .show)
        var changed = session
        XCTAssertEqual(changed.update(id: 5, title: "카메라", now: now + 2), .end)
        XCTAssertEqual(session.update(id: 5, title: nil, now: (now + 30).nextDown), .show)
        XCTAssertEqual(session.update(id: 5, title: nil, now: now + 30), .end)
        var stale = AccessSession()
        let deadline = stale.started + 6
        XCTAssertEqual(stale.update(id: 1, title: nil, now: deadline), .end)
    }
}

extension AccessSetupTests {
    func testVerifiedPaneHasNoThirtySecondLimit() {
        for title in ["기기 제어 및 데이터 접근", "Device Control & Data Access", "Device Control and Data Access"] {
            var session = AccessSession()
            let now = session.started
            XCTAssertEqual(session.update(id: 12, title: nil, now: now), .wait)
            XCTAssertEqual(session.update(id: 12, title: nil, now: now + 0.64), .wait)
            XCTAssertEqual(session.update(id: 12, title: nil, now: now + 0.66), .show)
            XCTAssertEqual(session.update(id: 12, title: title, now: now + 3), .show)
            XCTAssertEqual(session.update(id: 12, title: title, now: now + 40), .show)
            XCTAssertEqual(session.update(id: 12, title: nil, now: now + 41), .end)
        }
    }
}
