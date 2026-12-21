// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import DateCalendar

private func release(_ tag: String, draft: Bool = false, prerelease: Bool = false,
                     asset: String = "DateCalendar-macOS.zip", state: String = "uploaded") throws -> Data {
    try JSONSerialization.data(withJSONObject: [
        "tag_name": tag, "draft": draft, "prerelease": prerelease,
        "assets": [["name": asset, "state": state]],
        "body": "## 변경 사항\n- 알림 수정\n\n## Homebrew 설치\nbrew install ...\n## 참고\nmacOS 26 이상"
    ])
}

@Test func updatesUseNumericVersionOrder() throws {
    let data = try release("v1.10.0")
    let update = try #require(try AppRelease.update(in: data, installed: "1.9.9"))
    #expect(update.version == "1.10.0")
    #expect(update.page.absoluteString == "https://github.com/aodjo/dateCalendar/releases/tag/v1.10.0")
    #expect(update.notes == "변경 사항\n• 알림 수정\n\n참고\nmacOS 26 이상")
    for installed in ["1.10", "1.10.0", "1.10.1", "2.0.0"] {
        #expect(try AppRelease.update(in: data, installed: installed) == nil)
    }
}

@Test func updatesRequirePublishedMacBuild() throws {
    for data in try [release("v2.0.0", draft: true), release("v2.0.0", prerelease: true),
                     release("v2.0.0", asset: "source.zip"), release("v2.0.0", state: "starter"),
                     release("v2.0.0-rc.1"), release("v2.0.0/other"), release("v2..0"), Data()] {
        #expect(throws: (any Error).self) { try AppRelease.update(in: data, installed: "1.0.0") }
    }
}

@MainActor @Test func postponingAnUpdateOnlyAffectsAutomaticPromptsForThatVersion() throws {
    let name = "DateCalendarTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let now = Date()
    let controller = UpdateController(installed: "1.0.0", defaults: defaults)
    #expect(controller.shouldPrompt(version: "1.1.0", manual: false, now: now))
    defaults.set("1.1.0", forKey: "update.lastVersion")
    defaults.set(now, forKey: "update.lastShown")
    #expect(!controller.shouldPrompt(version: "1.1.0", manual: false, now: now.addingTimeInterval(43_200)))
    #expect(controller.shouldPrompt(version: "1.1.0", manual: false, now: now.addingTimeInterval(86_400)))
    #expect(controller.shouldPrompt(version: "1.1.0", manual: true, now: now))
    #expect(controller.shouldPrompt(version: "1.1.1", manual: false, now: now))
}
