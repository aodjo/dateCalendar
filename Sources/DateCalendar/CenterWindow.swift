import AppKit

// The AX references are immutable handles. AppKit windows stay on the main actor.
struct CenterWindow: @unchecked Sendable {
    struct Request: @unchecked Sendable {
        let pid: pid_t
        let display: CGRect
        let announced: AXUIElement?
        let requireRestingCard: Bool
    }

    // Serialize changes, including a cancelled open's rollback, before allowing
    // another request to move the same system window.
    actor Placement {
        func reserve(_ request: Request) -> CenterWindow? {
            guard !Task.isCancelled else { return nil }
            let result = reserveSpace(request)
            if Task.isCancelled {
                result?.restore()
                return nil
            }
            return result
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

    func slideAnchor() -> AXUIElement? {
        var item = element
        for index in 0..<5 {
            var values: CFArray?
            guard AXUIElementCopyAttributeValues(item, kAXChildrenAttribute as CFString, 0, 1, &values) == .success,
                  let child = (values as? [AXUIElement])?.first else { return nil }
            item = child
            if index == 2, Self.attribute(item, kAXRoleAttribute) as? String != "AXScrollArea" { return nil }
        }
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

    static func reserveSpace(_ request: Request) -> CenterWindow? {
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
            if request.requireRestingCard {
                guard let anchor = center.slideAnchor(),
                      let x = horizontalPosition(anchor),
                      abs(x - (display.maxX - Center.panelWidth)) <= 8 else { continue }
            }
            if frame.origin == center.shifted { return center }
            if frame.origin == center.origin, !Task.isCancelled, center.shift() {
                if center.position == center.shifted { return center }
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
