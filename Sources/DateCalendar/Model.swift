import Foundation

struct Month {
    let start: Date
    let days: [Date?]
    let calendar: Calendar

    init(_ date: Date, zone: TimeZone = .current) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        calendar = cal
        let first = cal.dateInterval(of: .month, for: date)!.start
        start = first
        let offset = cal.component(.weekday, from: first) - 1
        let count = cal.range(of: .day, in: .month, for: first)!.count
        days = (0..<42).map { i in
            guard (offset..<(offset + count)).contains(i) else { return nil }
            return cal.date(byAdding: .day, value: i - offset, to: first)
        }
    }

    func move(_ delta: Int) -> Month {
        Month(calendar.date(byAdding: .month, value: delta, to: start)!, zone: calendar.timeZone)
    }

    var title: String {
        "\(calendar.component(.year, from: start))년 \(calendar.component(.month, from: start))월"
    }
}

enum Center {
    // Notification Center uses a display-sized transparent window. Banners and
    // desktop widgets share its process, but do not match this geometry.
    static func matches(_ rect: CGRect, layer: Int, display: CGRect) -> Bool {
        (20...25).contains(layer) &&
        abs(rect.minX - display.minX) <= 1 && abs(rect.minY - display.minY) <= 1 &&
        abs(rect.width - display.width) <= 1 && abs(rect.height - display.height) <= 1
    }

    static let cardWidth: CGFloat = 344
    static let inset: CGFloat = 16
    static let panelWidth = cardWidth + inset

    // Clip the moving content at the physical screen edge. Only the resting
    // card has a trailing inset, including on a display with a right-side Dock.
    static func panel(in screen: CGRect, visible: CGRect) -> CGRect {
        CGRect(x: screen.maxX - panelWidth, y: visible.maxY - 311, width: panelWidth, height: 300)
    }
}

enum PermissionLabel {
    static func name(for version: OperatingSystemVersion) -> String {
        if version.majorVersion == 27 && version.minorVersion < 3 {
            return "기기 제어 및 데이터 접근"
        }
        return "손쉬운 사용"
    }
}
