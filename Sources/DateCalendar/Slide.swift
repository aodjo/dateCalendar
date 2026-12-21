// SPDX-License-Identifier: GPL-3.0-only
import AppKit

enum Slide {
    static let travel = Center.panelWidth + Center.inset

    // Critically damped approximation for an empty or inaccessible list.
    static func remaining(_ seconds: TimeInterval) -> CGFloat {
        let t = max(0, seconds) * 18
        return t >= 8 ? 0 : travel * (1 + t) * exp(-t)
    }

    // The system spring is already moving by the first visible window sample.
    // Skip its invisible lead-in instead of applying a second ease-in.
    static func opening(_ elapsed: TimeInterval) -> CGFloat {
        min(Center.panelWidth, remaining(elapsed))
    }

    static func closing(_ elapsed: TimeInterval, delay: TimeInterval = 0.073) -> CGFloat {
        travel - remaining(elapsed - delay)
    }

    // One AX reply may cover several display frames. Limit catch-up to the
    // speed of the slide and never replay frames that were missed.
    static func step(current: CGFloat, target: CGFloat?, elapsed: Double, delta: Double) -> CGFloat {
        let predicted = opening(elapsed)
        // A final, slightly stale opening sample must not pull the card back out.
        let entering = elapsed < 0.35 || (elapsed < 0.5 && (target ?? 0) < 12)
        let destination = entering ? min(current, predicted, target ?? travel) : (target ?? 0)
        let limit = min(1.0 / 60, max(0, delta)) * 3200
        return current + min(limit, max(-limit, destination - current))
    }

    static func displacement(x: CGFloat, restingX: CGFloat) -> CGFloat? {
        let distance = x - restingX
        guard (-3...travel + 4).contains(distance) else { return nil }
        return min(travel, max(0, distance))
    }
}

// One dismissal belongs to one visible Notification Center. A second
// click during dismissal cannot restart the clock or replay an old entry.
struct SlideDismissal {
    private(set) var pressed: TimeInterval?
    private var startOffset: CGFloat?
    private var delay: TimeInterval = 0.073

    mutating func press(at time: TimeInterval, duringEntry: Bool = false, outside: Bool = false) {
        guard pressed == nil else { return }
        pressed = time
        delay = duringEntry ? 0.025 : (outside ? 0.100 : 0.073)
    }

    mutating func offset(at time: TimeInterval, current: CGFloat, sample: CGFloat?,
                         sampledAt: TimeInterval) -> CGFloat? {
        guard let pressed else { return nil }
        let age = time - pressed
        // The click may have opened a different menu or been cancelled.
        // Only a new position from a still-open card can reverse a dismissal.
        if age > 0.5, let sample, sample < 8, sampledAt > pressed + 0.4 {
            self = SlideDismissal()
            return nil
        }
        guard age >= delay else { return nil }
        if startOffset == nil { startOffset = current }
        let start = startOffset ?? current
        let progress = Slide.closing(age, delay: delay) / Slide.travel
        let predicted = start + (Slide.travel - start) * progress
        let measured = sampledAt >= pressed + delay ? sample ?? 0 : 0
        return max(current, predicted, measured)
    }
}

// Only one AX query can be outstanding for a slide. A slow system process
// must not block the display link or queue stale positions for later frames.
private actor PositionReader {
    let window: CenterWindow
    private var anchor: AXUIElement?
    private var retryAfter = 0.0

    init(_ window: CenterWindow) { self.window = window }

    func position() -> CGFloat? {
        guard !Task.isCancelled else { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        if anchor == nil, now >= retryAfter {
            anchor = window.slideAnchor()
            retryAfter = now + 0.25
        }
        guard let anchor, !Task.isCancelled else { return nil }
        let value = CenterWindow.horizontalPosition(anchor)
        if value == nil { self.anchor = nil }
        return value
    }
}

@MainActor
final class CardSlide {
    private weak var panel: NSPanel?
    private let clip = NSView()
    private let content: NSView
    private var link: CADisplayLink?
    private var reader: PositionReader?
    private var sample: Task<Void, Never>?
    private var lastSample = 0.0
    private var target: CGFloat?
    private var began = 0.0
    private var previousFrame = 0.0
    private var received = 0.0
    private var current = Slide.travel
    private var dismissal = SlideDismissal()
    private var exitStart: Double?
    private var completion: (() -> Void)?
    private var exitFrom: CGFloat = 0

    init(panel: NSPanel, content: NSView) {
        self.panel = panel
        self.content = content
        clip.frame = NSRect(origin: .zero, size: panel.frame.size)
        clip.wantsLayer = true
        clip.layer?.masksToBounds = true
        content.frame = NSRect(x: 0, y: 0, width: Center.cardWidth, height: clip.bounds.height)
        clip.addSubview(content)
        panel.contentView = clip
    }

    func start(detected: TimeInterval) {
        stop()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            render(0)
            return
        }
        began = detected
        previousFrame = detected
        render(Slide.opening(ProcessInfo.processInfo.systemUptime - detected))
        guard let panel else { return }
        let link = panel.displayLink(target: self, selector: #selector(tick))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    func follow(_ window: CenterWindow) {
        guard link != nil, exitStart == nil else { return }
        sample?.cancel()
        sample = nil
        reader = PositionReader(window)
        lastSample = 0
        target = nil
    }

    func dismissalRequested(at time: TimeInterval, outside: Bool = false) {
        guard link != nil, exitStart == nil else { return }
        dismissal.press(at: time, duringEntry: time - began < 0.35, outside: outside)
        lastSample = 0
    }

    private func requestPosition(now: TimeInterval) {
        guard let reader, sample == nil else { return }
        if current == 0, dismissal.pressed == nil, now - lastSample < 0.030 { return }
        lastSample = now
        sample = Task { [weak self] in
            let x = await reader.position()
            guard !Task.isCancelled, let self, self.reader === reader else { return }
            self.sample = nil
            guard let x, let panel = self.panel,
                  let offset = Slide.displacement(x: x, restingX: panel.frame.minX) else { return }
            self.target = offset
            self.received = ProcessInfo.processInfo.systemUptime
        }
    }

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if let start = exitStart {
            let remaining = Slide.remaining(now - start)
            render(Slide.travel - (Slide.travel - exitFrom) * remaining / Slide.travel)
            if remaining == 0 { finish() }
            return
        }
        requestPosition(now: now)
        let lead = min(1.0 / 60, max(0, (link?.targetTimestamp ?? now) - now))
        let delta = now - previousFrame
        previousFrame = now
        let fresh = now - received < 0.12 ? target : nil
        if let goal = dismissal.offset(at: now + lead, current: current, sample: fresh, sampledAt: received) {
            render(Slide.step(current: current, target: goal, elapsed: 1, delta: delta))
            return
        }
        let elapsed = now - began
        // Preserve an outgoing gesture through a brief AX timeout.
        if fresh == nil, current >= Center.panelWidth, target != nil, now - received < 0.35 { return }
        render(Slide.step(current: current, target: fresh, elapsed: elapsed, delta: delta))
    }

    private func finish() {
        let done = completion
        stop()
        panel?.orderOut(nil)
        done?()
    }

    func exit(completion: (() -> Void)? = nil) {
        if let completion { self.completion = completion }
        guard exitStart == nil else { return }
        guard let panel, panel.isVisible, current < Center.panelWidth,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            finish()
            return
        }
        exitFrom = current
        exitStart = ProcessInfo.processInfo.systemUptime
        if link == nil { finish() }
    }

    private func render(_ distance: CGFloat) {
        guard let panel else { return }
        let scale = panel.backingScaleFactor
        let x = (distance * scale).rounded() / scale

        current = x
        if panel.ignoresMouseEvents != (x > 1) { panel.ignoresMouseEvents = x > 1 }
        if content.frame.minX != x {
            content.setFrameOrigin(CGPoint(x: x, y: 0))
            if x == 0 { panel.invalidateShadow() }
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        sample?.cancel()
        sample = nil
        reader = nil
        target = nil
        completion = nil
        dismissal = SlideDismissal()
        exitStart = nil
    }
}
