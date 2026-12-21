// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// The AX references are immutable handles. AppKit windows stay on the main actor.
struct CenterWindow: @unchecked Sendable {
    enum Content {
        case list, banner, unknown

        init(identifier: String?, subrole: String?) {
            if subrole == "AXNotificationCenterBanner" {
                self = .banner
            } else if identifier == "AXNotificationListItems" {
                self = .list
            } else {
                self = .unknown
            }
        }
    }

    enum Reservation {
        case reserved(CenterWindow)
        case banner
    }

    // AX announces the dialog before WindowServer publishes its bounds. Start
    // identifying the list then, so a normal entry can slide while we move it.
    struct Candidate: @unchecked Sendable {
        let window: AXUIElement
        private var listFrame: CGRect?
        private var listVerifiedAt: TimeInterval?

        init(_ window: AXUIElement) { self.window = window }

        func prepared() -> Candidate {
            var result = self
            AXUIElementSetMessagingTimeout(window, 0.1)
            if let frame = CenterWindow.inspect(window), CenterWindow.content(of: window) == .list {
                result.listFrame = frame
                result.listVerifiedAt = ProcessInfo.processInfo.systemUptime
            }
            return result
        }

        func justVerifiedList(on display: CGRect) -> Bool {
            guard let listVerifiedAt, listFrame == display else { return false }
            return ProcessInfo.processInfo.systemUptime - listVerifiedAt < 0.1
        }
    }

    struct Request: @unchecked Sendable {
        let pid: pid_t
        let display: CGRect
        let announced: AXUIElement?
        let requireRestingCard: Bool
    }

    // Serialize changes, including a cancelled open's rollback, before allowing
    // another request to move the same system window.
    actor Placement {
        func reserve(_ request: Request) -> Reservation? {
            guard !Task.isCancelled else { return nil }
            let result = reserveSpace(request)
            if Task.isCancelled {
                if case let .reserved(center) = result { center.restore() }
                return nil
            }
            return result
        }

        func isBanner(_ window: CenterWindow) -> Bool {
            !Task.isCancelled && content(of: window.element) == .banner
        }

        func restore(_ window: CenterWindow) { window.restore() }
    }

    let element: AXUIElement
    let origin: CGPoint
    static let offset: CGFloat = 312

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, key as CFString, &value)
        return value
    }

    private static func firstChild(_ item: AXUIElement) -> AXUIElement? {
        var values: CFArray?
        guard AXUIElementCopyAttributeValues(item, kAXChildrenAttribute as CFString, 0, 1, &values) == .success else { return nil }
        return (values as? [AXUIElement])?.first
    }

    // A banner and the open center can reuse the very same system dialog.
    // Inspect the scroll area's container, never the notification text.
    private static func container(in element: AXUIElement) -> AXUIElement? {
        var item = element
        for _ in 0..<3 {
            guard let child = Self.firstChild(item) else { return nil }
            item = child
        }
        guard Self.attribute(item, kAXRoleAttribute) as? String == "AXScrollArea" else { return nil }
        return firstChild(item)
    }

    private static func content(of window: AXUIElement) -> Content {
        guard let container = container(in: window) else { return .unknown }
        var values: CFArray?
        let keys = [kAXIdentifierAttribute, kAXSubroleAttribute] as CFArray
        guard AXUIElementCopyMultipleAttributeValues(container, keys, [], &values) == .success,
              let fields = values as? [AnyObject], fields.count == 2 else { return .unknown }
        return Content(identifier: fields[0] as? String, subrole: fields[1] as? String)
    }

    func slideAnchor() -> AXUIElement? {
        guard let container = Self.container(in: element),
              let item = Self.firstChild(container) else { return nil }
        AXUIElementSetMessagingTimeout(item, 0.04)
        return item
    }

    static func horizontalPosition(_ element: AXUIElement) -> CGFloat? {
        point(element)?.x
    }

    private var position: CGPoint? { Self.point(element) }

    private static func point(_ element: AXUIElement) -> CGPoint? {
        guard let value = Self.attribute(element, kAXPositionAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(value as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    private var shifted: CGPoint { CGPoint(x: origin.x, y: origin.y + Self.offset) }

    // Fetch geometry and role in one round trip while Notification Center is opening.
    static func inspect(_ window: AXUIElement) -> CGRect? {
        let keys = [kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute] as CFArray
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(window, keys, [], &values) == .success,
              let fields = values as? [AnyObject], fields.count == 3,
              fields[0] as? String == "AXSystemDialog",
              CFGetTypeID(fields[1]) == AXValueGetTypeID(),
              CFGetTypeID(fields[2]) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(fields[1] as! AXValue, .cgPoint, &point),
              AXValueGetValue(fields[2] as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    func shift() -> Bool {
        move(to: shifted)
    }

    private static func reserveSpace(_ request: Request) -> Reservation? {
        let display = request.display
        let app = AXUIElementCreateApplication(request.pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        let windows = request.announced.map { [$0] } ?? (attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? [])
        for window in windows {
            guard !Task.isCancelled else { return nil }
            AXUIElementSetMessagingTimeout(window, 0.1)
            let center = CenterWindow(element: window, origin: display.origin)
            guard let frame = inspect(window), frame.size == display.size else { continue }
            guard frame.origin == center.origin || frame.origin == center.shifted else { continue }
            switch content(of: window) {
            case .banner: return .banner
            case .unknown: continue
            case .list: break
            }
            if request.requireRestingCard {
                guard let anchor = center.slideAnchor(),
                      let x = horizontalPosition(anchor),
                      abs(x - (display.maxX - Center.panelWidth)) <= 8 else { continue }
            }
            if frame.origin == center.shifted { return .reserved(center) }
            if frame.origin == center.origin, !Task.isCancelled, center.shift() {
                if center.position == center.shifted { return .reserved(center) }
                _ = center.move(to: center.origin)
            }
        }
        return nil
    }

    private func move(to point: CGPoint) -> Bool {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success
    }

    func restore() {
        if position == shifted { _ = move(to: origin) }
    }
}
