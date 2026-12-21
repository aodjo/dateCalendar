// SPDX-License-Identifier: GPL-3.0-only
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

@Test func fullScreenBannerIsNotAnOpenNotificationCenter() {
    let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    #expect(Center.matches(display, layer: 23, display: display))
    typealias Content = CenterWindow.Content
    #expect(Content(identifier: UUID().uuidString, subrole: "AXNotificationCenterBanner") == .banner)
    #expect(Content(identifier: "AXNotificationListItems", subrole: "AXNotificationCenterBanner") == .banner)
    #expect(Content(identifier: nil, subrole: nil) == .unknown)
    #expect(Content(identifier: "widgets-overlay-view", subrole: nil) == .unknown)
    #expect(Content(identifier: "AXNotificationListItems", subrole: nil) == .list)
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

@Test func slide() {
    #expect(Slide.remaining(0) == Slide.travel)
    #expect(Slide.displacement(x: 1452, restingX: 1368) == 84)
    #expect(Slide.remaining(0.5) == 0)
    #expect(Slide.displacement(x: -808, restingX: -938) == 130)
    #expect(Slide.displacement(x: 0, restingX: 1368) == nil)
    let frames = (0...60).map { Slide.opening(Double($0) / 120) }
    #expect(frames.first! <= Center.panelWidth)
    #expect(frames[3] < Center.panelWidth)
    #expect(Slide.step(current: 1, target: 8, elapsed: 0.37, delta: 1.0 / 60) <= 1)
    #expect(Slide.closing(0) == 0)
    #expect(Slide.closing(0.15) > 100)
    #expect(frames[12] < 344)
    #expect(frames[24] < 100)
    #expect(frames == frames.sorted(by: >))
    #expect(frames.last == 0)
}

@Test func permissionLabel() {
    for (major, minor, expected) in [(26, 6, "손쉬운 사용"), (27, 0, "기기 제어 및 데이터 접근"),
                                     (27, 2, "기기 제어 및 데이터 접근"), (27, 3, "손쉬운 사용")] {
        let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1)
        #expect(PermissionLabel.name(for: version) == expected)
    }
}

@Test func animationClipsOnlyAtScreenEdge() {
    let screen = CGRect(x: -2498, y: 1477, width: 1920, height: 1080)
    let panel = Center.panel(in: screen, visible: screen.insetBy(dx: 50, dy: 30))
    let moving = CGRect(x: panel.minX + 352, y: panel.minY, width: Center.cardWidth, height: panel.height)
    #expect(panel.intersection(moving).width == 8)
    #expect(panel.intersection(moving).maxX == screen.maxX)
    #expect(panel.minX + Center.cardWidth == screen.maxX - 16)
}

@Test func delayedPositionDoesNotJumpOrReverseEntry() {
    for rate in [60.0, 120.0] {
        var x = Slide.travel
        for frame in 1...Int(rate / 2) {
            let elapsed = Double(frame) / rate
            let sample: CGFloat? = elapsed < 0.08 ? nil : (elapsed < 0.13 ? 80 : 0)
            let next = Slide.step(current: x, target: sample, elapsed: elapsed, delta: 1 / rate)
            #expect(next <= x)
            #expect(x - next <= 3200 / rate + 0.001)
            x = next
        }
        #expect(x == 0)
        let outward = Slide.step(current: x, target: 100, elapsed: 1, delta: 1 / rate)
        #expect(outward > 0)
        #expect(Slide.step(current: outward, target: 0, elapsed: 1.1, delta: 1 / rate) == 0)
    }
}

@Test func closingMidEntryCannotResumeTheOldSlide() {
    for initial in [0.0, 35, 150, 310, 360] {
        var close = SlideDismissal()
        close.press(at: 1)
        var position: CGFloat = initial
        for frame in 0...55 {
            let time = 1.08 + Double(frame) / 120
            if frame == 16 { close.press(at: time) }
            let goal = close.offset(at: time, current: position, sample: 0, sampledAt: 1.02)
            #expect(goal != nil)
            let next = Slide.step(current: position, target: goal, elapsed: 1, delta: 1.0 / 120)
            #expect(next >= position)
            position = next
        }
        #expect(position >= Center.panelWidth)
        #expect(close.offset(at: 1.7, current: position, sample: 0, sampledAt: 1.65) == nil)
        #expect(close.pressed == nil)
    }
}

@Test func threeClicksPerSecondIgnoreCancelledWindows() {
    var clock = ClockInput()
    clock.press(at: 0)
    #expect(clock.visible(at: 0.08) == .immediate)
    for i in 1...12 {
        let t = Double(i) / 3
        clock.press(at: t)
        #expect(clock.visible(at: t + 0.01) == .wait)
        #expect(clock.visible(at: t + 0.33) == .wait)
        clock.missing(at: t + 0.331)
    }
    #expect(clock.visible(at: 4.5) == .wait)
    #expect(clock.visible(at: 4.85) == .confirm)
    clock.confirmed()
    #expect(clock.visible(at: 5) == .immediate)
}

@Test func closingAfterRapidInputNeverReplaysAWindow() {
    var clock = ClockInput()
    clock.press(at: 1)
    clock.press(at: 1.33)
    #expect(clock.visible(at: 1.6) == .wait)
    clock.missing(at: 1.8)
    #expect(clock.visible(at: 1.9) == .wait)
    clock.missing(at: 2.1)
    clock.press(at: 3)
    #expect(clock.visible(at: 3.1) == .immediate)
}

@Test func rapidClicksRequireLivePositionBeforeRevealingCalendar() {
    var clock = ClockInput()
    clock.press(at: 0)
    clock.press(at: 0.333)
    #expect(clock.visible(at: 0.36) == .wait)
    #expect(clock.visible(at: 0.76) == .confirm)
    #expect(clock.needsMotionCheck(at: 0.76))
    clock.press(at: 0.77)
    #expect(clock.visible(at: 0.78) == .wait)
    clock.missing(at: 0.88)
    #expect(clock.visible(at: 1.3) == .wait)
    #expect(clock.needsMotionCheck(at: 1.4))
    #expect(!clock.needsMotionCheck(at: 2.1))
}

@Test func outsideClicksLeaveCalendarAndNotificationControlsAlone() {
    let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    let card = Center.panel(in: screen, visible: CGRect(x: 0, y: 58, width: 1728, height: 1026))
    func outside(_ x: CGFloat, _ y: CGFloat) -> Bool {
        Center.outsideClick(CGPoint(x: x, y: y), screen: screen, panel: card)
    }
    #expect(outside(670, 532))
    #expect(outside(-100, 532))
    #expect(outside(1600, 1350))
    #expect(!outside(1650, 1100))
    #expect(!outside(card.midX, card.midY))
    #expect(!outside(card.midX, card.minY - 60))
}

@Test func outsideDismissalDoesNotWaitForAnAccessibilitySample() {
    var dismissal = SlideDismissal()
    dismissal.press(at: 1, outside: true)
    let first = dismissal.offset(at: 1.14, current: 0, sample: nil, sampledAt: 0)
    #expect((first ?? 0) > 0)
    let second = dismissal.offset(at: 1.23, current: first ?? 0, sample: 0, sampledAt: 1)
    #expect((second ?? 0) > (first ?? 0))
    #expect(dismissal.offset(at: 1.55, current: 360, sample: 0, sampledAt: 1.54) == nil)
}
