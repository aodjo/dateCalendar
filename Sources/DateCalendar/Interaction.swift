// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

enum Control: CaseIterable {
    case previous, today, next, settings, collapse
}

@MainActor
final class Interaction: ObservableObject {
    @Published var month = Month(.now)
    var buttons: [Control: CGRect] = [:]
    var close: () -> Void = {}
    var settings: () -> Void = {}
    private var tap: CFMachPort?
    private var pressed: Control?
    weak var panel: NSPanel?

    func perform(_ control: Control) {
        switch control {
        case .previous: month = month.move(-1)
        case .next: month = month.move(1)
        case .today: month = Month(.now)
        case .settings: settings()
        case .collapse: close()
        }
    }

    func button(at point: CGPoint) -> Control? {
        buttons.first { $0.value.contains(point) }?.key
    }

    // macOS dismisses Notification Center on outside clicks. When authorized,
    // handle just our own controls before the system observes an outside click.
    func start() {
        guard AXIsProcessTrusted() else { return }
        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, context in
            let owner = Unmanaged<Interaction>.fromOpaque(context!).takeUnretainedValue()
            let point = event.location
            let handled = MainActor.assumeIsolated { owner.handle(type, at: point) }
            return handled ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: CGEventMask(mask), callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
    }

    private func handle(_ type: CGEventType, at point: CGPoint) -> Bool {
        guard let panel, panel.isVisible, !panel.ignoresMouseEvents, let primary = NSScreen.screens.first else { return false }
        let screenPoint = CGPoint(x: point.x, y: primary.frame.maxY - point.y)
        let local = CGPoint(x: screenPoint.x - panel.frame.minX, y: panel.frame.maxY - screenPoint.y)
        if type == .leftMouseDown {
            guard let control = button(at: local),
                  NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0) == panel.windowNumber
            else { return false }
            pressed = control
            return true
        }
        if type == .leftMouseUp, let control = pressed {
            pressed = nil
            if button(at: local) == control {
                DispatchQueue.main.async { [weak self] in self?.perform(control) }
            }
            return true
        }
        return false
    }

    func stop() {
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        pressed = nil
    }
}
