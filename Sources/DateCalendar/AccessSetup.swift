// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/** Keeps the actual application bundle available while System Settings has focus. */
@MainActor
final class AccessSetupController {
    private let strip = NSPanel(contentRect: NSRect(origin: .zero, size: AccessStrip.size),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private var tracking: Timer?
    private var session = AccessSession()
    private var navigationMonitor: Any?
    private var activationObserver: NSObjectProtocol?
    private var press: CGPoint?
    private var request: UUID?
    private var initiallyTrusted = false

    init() {
        strip.identifier = NSUserInterfaceItemIdentifier("datecalendar.accessStrip")
        strip.isReleasedWhenClosed = false
        strip.level = .floating
        strip.hidesOnDeactivate = false
        strip.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        strip.isOpaque = false
        strip.backgroundColor = .clear
        strip.hasShadow = true
        strip.animationBehavior = .none
    }

    @discardableResult
    func present() -> Bool {
        stopTracking()
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
              NSWorkspace.shared.open(url) else { return false }
        initiallyTrusted = AXIsProcessTrusted()
        let token = UUID()
        request = token
        session = AccessSession()
        strip.contentView = NSHostingView(rootView: AccessStrip { [weak self] in
            guard let self, self.request == token else { return }
            self.stopTracking()
        })
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let settings = app.bundleIdentifier == "com.apple.systempreferences"
            MainActor.assumeIsolated {
                guard let self, self.request == token else { return }
                if settings { self.session.hasEnteredSettings = true }
                else { self.stopTracking() }
            }
        }
        navigationMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp, .otherMouseDown, .rightMouseDown, .swipe]
        ) { [weak self] event in
            guard let self, self.request == token else { return }
            switch event.type {
            case .leftMouseDown:
                self.press = NSEvent.mouseLocation
            case .leftMouseUp:
                guard let start = self.press else { return }
                self.press = nil
                let end = NSEvent.mouseLocation
                if hypot(end.x - start.x, end.y - start.y) < 5 { self.stopTracking() }
            default:
                self.stopTracking()
            }
        }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.request == token else { return }
                self.followSettings()
            }
        }
        tracking = timer
        RunLoop.main.add(timer, forMode: .common)
        followSettings()
        return true
    }

    func stopTracking() {
        request = nil
        tracking?.invalidate()
        tracking = nil
        if let navigationMonitor { NSEvent.removeMonitor(navigationMonitor) }
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        navigationMonitor = nil
        activationObserver = nil
        press = nil
        strip.orderOut(nil)
    }

    private func followSettings() {
        let trusted = AXIsProcessTrusted()
        if trusted && !initiallyTrusted { stopTracking(); return }
        let screens = NSScreen.screens
        let now = ProcessInfo.processInfo.systemUptime
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.systempreferences" else {
            if session.hasEnteredSettings || now > session.started + 5 { stopTracking() }
            return
        }
        session.hasEnteredSettings = true
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        guard let primary = screens.first,
              let window = windows?.first(where: {
                  $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0
              }),
              let id = window[kCGWindowNumber as String] as? CGWindowID,
              let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds), rect.width >= AccessStrip.size.width else {
            if session.windowID != nil || now > session.started + 5 { stopTracking() }
            return
        }
        var title = window[kCGWindowName as String] as? String
        if title?.isEmpty != false, trusted {
            let application = AXUIElementCreateApplication(app.processIdentifier)
            var focused: CFTypeRef?
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &focused) == .success,
               let focused, CFGetTypeID(focused) == AXUIElementGetTypeID(),
               AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXTitleAttribute as CFString, &value) == .success {
                title = value as? String
            }
        }
        switch session.update(id: id, title: title, now: now) {
        case .wait: return
        case .end:
            stopTracking()
            return
        case .show: break
        }
        let frame = CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        let anchor = CGPoint(x: frame.midX, y: frame.minY + 1)
        let screen = screens.first { $0.frame.contains(anchor) } ?? screens.first { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) } ?? primary
        let origin = AccessStrip.origin(window: frame, visible: screen.visibleFrame)
        if strip.frame.origin != origin { strip.setFrameOrigin(origin) }
        if !strip.isVisible {
            strip.orderFrontRegardless()
        }
    }
}

struct AccessSession {
    enum Decision { case wait, show, end }

    let started: TimeInterval
    var hasEnteredSettings = false
    private(set) var windowID: CGWindowID?
    private var firstWindowTime: TimeInterval?
    private var verified = false
    private var sawDifferentPane = false

    init(started: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.started = started
    }

    mutating func update(id: CGWindowID, title: String?, now: TimeInterval) -> Decision {
        if let windowID, windowID != id { return .end }
        if windowID == nil && now > started + 5 { return .end }
        if firstWindowTime == nil { firstWindowTime = now }
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch name {
        case "기기 제어 및 데이터 접근", "손쉬운 사용", "Accessibility", "Device Control & Data Access", "Device Control and Data Access":
            verified = true
        case "":
            if verified || now >= started + 30 { return .end }
            guard !sawDifferentPane, now >= (firstWindowTime ?? now) + 0.65 else { return .wait }
        default:
            sawDifferentPane = true
            return windowID == nil ? .wait : .end
        }
        windowID = id
        return .show
    }
}

struct AccessStrip: View {
    nonisolated static let size = CGSize(width: 260, height: 54)
    let close: () -> Void

    nonisolated static func origin(window: CGRect, visible: CGRect) -> CGPoint {
        let gap: CGFloat = 6
        let below = window.minY - size.height - gap
        let y = below >= visible.minY ? below : max(visible.minY, window.minY) + gap
        let x = window.midX - size.width / 2
        return CGPoint(x: min(max(visible.minX, x), visible.maxX - size.width).rounded(),
                       y: min(y, visible.maxY - size.height).rounded())
    }

    var body: some View {
        HStack(spacing: 9) {
            BundleDragIcon(onDrop: close).frame(width: 42, height: 42)
                .help("DateCalendar.app을 위 목록으로 드래그하세요")
            Label("위 목록으로 드래그하세요", systemImage: "arrow.up")
            Spacer(minLength: 0)
            Button(action: close) { Image(systemName: "xmark.circle.fill").font(.system(size: 16)) }
                .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("닫기")
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.leading, 7).padding(.trailing, 13)
        .frame(width: Self.size.width, height: Self.size.height)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

struct BundleDragIcon: NSViewRepresentable {
    var onDrop: (() -> Void)? = nil

    func makeNSView(context: Context) -> BundleDragView {
        let view = BundleDragView()
        view.onDrop = onDrop
        view.isEnabled = true
        view.image = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.setAccessibilityLabel(Bundle.main.bundleURL.lastPathComponent)
        return view
    }

    func updateNSView(_ nsView: BundleDragView, context: Context) {}
}

final class BundleDragView: NSImageView, NSDraggingSource {
    var onDrop: (() -> Void)?

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if !operation.isEmpty { onDrop?() }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {}

    static func writer(for url: URL) -> NSURL? {
        guard url.isFileURL, url.pathExtension == "app" else { return nil }
        return url as NSURL
    }

    override func mouseDragged(with event: NSEvent) {
        guard let image, let writer = Self.writer(for: Bundle.main.bundleURL) else { return }
        let item = NSDraggingItem(pasteboardWriter: writer)
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}
