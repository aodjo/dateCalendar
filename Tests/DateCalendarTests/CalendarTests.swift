import Testing
import Foundation
@testable import DateCalendar

@Test func months() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
    let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let month = Month(date, zone: cal.timeZone)
    #expect(month.days.count == 42)
    #expect(month.days[22] == date)
    #expect(month.move(1).title == "2027년 1월")
    #expect(month.move(-1).title == "2026년 11월")
    #expect(month.move(-34).days.compactMap { $0 }.count == 29)
    #expect(month.move(1).days[35] != nil)
}

@Test func windows() {
    let display = CGRect(x: -2498, y: -1440, width: 1920, height: 1080)
    #expect(Center.matches(display, layer: 23, display: display))
    #expect(!Center.matches(display, layer: -2147483601, display: display))
    #expect(!Center.matches(CGRect(x: 1368, y: 44, width: 344, height: 74), layer: 23, display: display))
    #expect(!Center.matches(display.offsetBy(dx: 1920, dy: 0), layer: 23, display: display))
    #expect(Center.panel(in: CGRect(x: 0, y: 0, width: 1728, height: 1117), visible: CGRect(x: 0, y: 58, width: 1728, height: 1026)) ==
            CGRect(x: 1368, y: 773, width: 360, height: 300))
}

@Test func spacing() {
    for (display, inset, firstAlertTop) in [(CGRect(x: 0, y: 0, width: 1728, height: 1117), 33.0, 44.0),
                                            (CGRect(x: -2498, y: -1440, width: 1920, height: 1080), 30.0, 42.0)] {
        let visible = CGRect(x: display.minX, y: 0, width: display.width, height: display.height - inset)
        let card = Center.panel(in: display, visible: visible)
        let bottom = display.height - card.minY
        #expect(firstAlertTop + CenterWindow.offset - bottom >= 12)
        #expect(card.maxX == display.maxX)
        #expect(card.minX + Center.cardWidth == display.maxX - 16)
    }
}

@Test func permissionLabel() {
    for (major, minor, expected) in [(26, 6, "손쉬운 사용"), (27, 0, "기기 제어 및 데이터 접근"),
                                     (27, 2, "기기 제어 및 데이터 접근"), (27, 3, "손쉬운 사용")] {
        let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1)
        #expect(PermissionLabel.name(for: version) == expected)
    }
}
