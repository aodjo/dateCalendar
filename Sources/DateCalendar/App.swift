// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import ServiceManagement
import SwiftUI

final class PassivePanel: NSPanel {
    let model = Interaction()
    var slide: CardSlide?
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@main
@MainActor
final class App: NSObject, NSApplicationDelegate {
    static func main() {
        let application = NSApplication.shared
        let delegate = App()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    private lazy var card = makeCard(frame: NSRect(x: 0, y: 0, width: Center.panelWidth, height: 300))
    private let placement = CenterWindow.Placement()
    private var failures = 0
    private var opening: Task<Void, Never>?
    private var moved: CenterWindow?
    private var collapsed = false
    private var showing = false
    private var observer: AXObserver?
    private var clickMonitor: Any?
    private var localClickMonitor: Any?
    private var openingScan: Timer?
    private var clockInput = ClockInput()
    private var announced: Task<CenterWindow.Candidate, Never>?
    private var announcementTime = 0.0
    private var dialog: AXUIElement?
    private var retiredUntil = 0.0
    private var centerPID: pid_t?
    private var screenID: CGDirectDisplayID?
    private lazy var guide = AccessSetupController()
    private let updates = UpdateController()
    private var preferences: NSWindow?
    private var timer: Timer?
    private var nextTrustCheck = 0.0
    private var trusted = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshPID),
            name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshPID),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        refreshPID()
        card.contentView?.layoutSubtreeIfNeeded()
        card.display()
        if !AXIsProcessTrusted() { showPreferences() }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.mouseDown(event)
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.mouseDown(event)
            return event
        }
        let timer = Timer(timeInterval: 0.075, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if self?.openingScan == nil { self?.update() }
            }
        }
        timer.tolerance = 0.012
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        update()
        updates.start()
    }

    private func mouseDown(_ event: NSEvent) {
        guard trusted else { return }
        let time = event.timestamp
        let mouse: CGPoint
        if let point = event.cgEvent?.location, let primary = NSScreen.screens.first {
            mouse = CGPoint(x: point.x, y: primary.frame.maxY - point.y)
        } else {
            mouse = NSEvent.mouseLocation
        }
        if showing, !collapsed, let display = card.screen,
           Center.outsideClick(mouse, screen: display.frame, panel: card.frame) {
            card.slide?.dismissalRequested(at: time, outside: true)
            return
        }
        guard let screen = NSScreen.screens.first(where: {
            $0.frame.contains(mouse) && $0.frame.maxY - mouse.y < max(36, $0.safeAreaInsets.top)
                && $0.frame.maxX - mouse.x < 190
        }) else { return }

        clockInput.press(at: time)
        if clockInput.burst {
            openingScan?.invalidate()
            openingScan = nil
            // Do not let a pending placement, warmup or slide outlive the click.
            removeCard()
            return
        }
        if showing {
            if card.screen == screen { card.slide?.dismissalRequested(at: time) }
            return
        }
        // Only warm the panel here. A click near the clock is not proof that
        // Notification Center has opened (e.g. Control Center, menu extras).
        if !card.isVisible {
            card.setFrame(Center.panel(in: screen.frame, visible: screen.visibleFrame), display: false)
            card.level = Self.waitingLevel
            card.ignoresMouseEvents = true
            card.alphaValue = 0
            card.orderFrontRegardless()
            card.display()
        }
        scanForOpening()
    }

    private func scanForOpening() {
        openingScan?.invalidate()
        let deadline = ProcessInfo.processInfo.systemUptime + 1
        let scan = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.showing || ProcessInfo.processInfo.systemUptime >= deadline {
                    if !self.showing { self.card.orderOut(nil) }
                    self.openingScan?.invalidate()
                    self.openingScan = nil
                } else {
                    self.update()
                }
            }
        }
        openingScan = scan
        RunLoop.main.add(scan, forMode: .common)
    }

    @objc private func refreshPID() {
        let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first?.processIdentifier
        guard pid != centerPID else { return }
        if centerPID != nil { endSession() }
        centerPID = pid
        observeCenter()
    }

    private func observeCenter() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            self.observer = nil
        }
        guard trusted, let centerPID else { return }
        var newObserver: AXObserver?
        let callback: AXObserverCallback = { _, window, notification, context in
            guard let context else { return }
            let app = Unmanaged<App>.fromOpaque(context).takeUnretainedValue()
            let destroyed = notification as String == kAXUIElementDestroyedNotification
            MainActor.assumeIsolated {
                if destroyed { app.destroyed(window) }
                else { app.created(window) }
            }
        }
        guard AXObserverCreate(centerPID, callback, &newObserver) == .success, let newObserver,
              AXObserverAddNotification(newObserver, AXUIElementCreateApplication(centerPID),
                                        kAXWindowCreatedNotification as CFString,
                                        Unmanaged.passUnretained(self).toOpaque()) == .success else { return }
        AXObserverAddNotification(newObserver, AXUIElementCreateApplication(centerPID),
                                  kAXUIElementDestroyedNotification as CFString,
                                  Unmanaged.passUnretained(self).toOpaque())
        observer = newObserver
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .commonModes)
    }

    private func endSession() {
        removeCard(restore: false)
        dialog = nil
        screenID = nil
        collapsed = false
    }

    private func destroyed(_ window: AXUIElement) {
        guard let dialog, CFEqual(dialog, window) else { return }
        endSession()
        // WindowServer can report the retired surface for several more frames.
        // Do not mistake that surface for a second opening.
        retiredUntil = ProcessInfo.processInfo.systemUptime + 0.24
    }

    private func created(_ window: AXUIElement) {
        guard trusted, !showing, !collapsed else { return }
        retiredUntil = 0
        if clockInput.burst {
            clockInput.missing(at: ProcessInfo.processInfo.systemUptime)
            return
        }
        let candidate = CenterWindow.Candidate(window)
        announced = Task.detached(priority: .userInitiated) { candidate.prepared() }
        announcementTime = ProcessInfo.processInfo.systemUptime
        scanForOpening()
        update()
    }

    private func target() -> (NSScreen, CGDirectDisplayID, Bool)? {
        guard let centerPID,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0) as? [[String:Any]] else { return nil }
        for item in list where item[kCGWindowOwnerPID as String] as? pid_t == centerPID {
            guard let layer = item[kCGWindowLayer as String] as? Int, layer >= 20,
                  let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { continue }
            for screen in NSScreen.screens {
                guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { continue }
                let display = CGDisplayBounds(id)
                if Center.matches(rect, layer: layer, display: display) { return (screen, id, false) }
                if Center.matches(rect, layer: layer, display: display.offsetBy(dx: 0, dy: CenterWindow.offset)) {
                    return (screen, id, true)
                }
            }
        }
        return nil
    }

    private func removeCard(restore: Bool = true) {
        opening?.cancel()
        opening = nil
        failures = 0
        announced = nil
        card.model.stop()
        card.slide?.stop()
        card.orderOut(nil)
        showing = false
        // Once the system window has disappeared, never reposition its successor.
        if restore, let moved { Task { await placement.restore(moved) } }
        moved = nil
    }

    private func bannerDetected() {
        openingScan?.invalidate()
        openingScan = nil
        if showing || card.isVisible { removeCard() }
        dialog = nil
        // Keep polling. Opening the center over a banner need not create a window.
        clockInput.missing(at: ProcessInfo.processInfo.systemUptime)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        openingScan?.invalidate()
        guide.stopTracking()
        moved?.restore()
        removeCard(restore: false)
    }

    private func update() {
        let now = ProcessInfo.processInfo.systemUptime
        if now >= nextTrustCheck {
            let allowed = AXIsProcessTrusted()
            if trusted != allowed {
                trusted = allowed
                observeCenter()
            }
            nextTrustCheck = now + 1
        }
        guard trusted, let centerPID, let (screen, id, shifted) = target() else {
            if screenID != nil { endSession() }
            clockInput.missing(at: now)
            retiredUntil = 0
            return
        }
        guard now >= retiredUntil else { return }
        if screenID != id {
            if screenID != nil { removeCard() }
            dialog = nil
            screenID = id
            collapsed = false
        }
        guard !collapsed else { return }
        let decision = clockInput.visible(at: now)
        guard decision != .wait else { return }
        let frame = Center.panel(in: screen.frame, visible: screen.visibleFrame)
        if card.frame != frame { card.setFrame(frame, display: true) }
        guard opening == nil else { return }
        if shifted, let moved {
            // Closing the list can leave a banner in the same shifted dialog.
            opening = Task { [weak self, placement] in
                let banner = await placement.isBanner(moved)
                guard !Task.isCancelled, let self else { return }
                self.opening = nil
                if banner { self.bannerDetected() }
            }
            return
        }
        // macOS can reset its frame during entry. Repair only the frame, without
        // replaying the slide, reattaching the event tap or changing the month.
        if !shifted { card.level = Self.waitingLevel }
        let recent = now - announcementTime < 0.5 ? announced : nil
        announced = nil
        let requireRestingCard = clockInput.needsMotionCheck(at: now)
        opening = Task { [weak self, placement] in
            let candidate = await recent?.value
            guard !Task.isCancelled, let self else { return }
            let display = CGDisplayBounds(id)
            if !self.showing, decision == .immediate, candidate?.justVerifiedList(on: display) == true {
                self.presentCard(at: now)
            }
            let request = CenterWindow.Request(pid: centerPID, display: display,
                                               announced: candidate?.window, requireRestingCard: requireRestingCard)
            let reservation = await placement.reserve(request)
            guard !Task.isCancelled else { return }
            self.opening = nil
            if case .banner = reservation {
                self.bannerDetected()
                return
            }
            guard case let .reserved(result) = reservation else {
                // A window can appear before its list is populated. An unknown
                // container cannot authorize entry or permanently suppress it.
                guard self.showing, !request.requireRestingCard else { return }
                self.failures += 1
                if self.failures >= 4 {
                    self.removeCard()
                }
                return
            }
            if !self.showing {
                // AX has verified the new position. WindowServer may still report
                // the old bounds for a frame, so only confirm the display here.
                guard let (_, currentID, _) = self.target(), currentID == id else {
                    await placement.restore(result)
                    return
                }
                self.clockInput.confirmed()
                self.presentCard(at: now)
            }
            self.failures = 0
            let initial = self.moved == nil
            let changed = self.moved.map { !CFEqual($0.element, result.element) } ?? true
            self.dialog = result.element
            self.moved = result
            if changed { self.card.slide?.follow(result) }
            self.card.level = .statusBar
            if initial { self.card.model.start() }
        }
    }

    private func presentCard(at time: TimeInterval) {
        if !card.model.month.calendar.isDate(card.model.month.start, equalTo: .now, toGranularity: .month) {
            card.model.month = Month(.now)
        }
        card.level = Self.waitingLevel
        card.slide?.start(detected: time)
        if !card.isVisible { card.orderFrontRegardless() }
        card.alphaValue = 1
        showing = true
    }

    private static let waitingLevel = NSWindow.Level(rawValue: 19)

    private func makeCard(frame: CGRect) -> PassivePanel {
        let card = PassivePanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        card.animationBehavior = .none
        card.isOpaque = false
        card.backgroundColor = .clear
        card.hasShadow = true
        card.level = .statusBar
        card.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        card.hidesOnDeactivate = false
        card.model.panel = card
        card.model.close = { [weak self] in
            self?.opening?.cancel()
            self?.opening = nil
            self?.collapsed = true
            self?.card.model.stop()
            self?.card.slide?.exit { [weak self] in self?.removeCard() }
        }
        card.model.settings = { [weak self] in self?.showPreferences() }
        card.slide = CardSlide(panel: card, content: NSHostingView(rootView: Card(model: card.model)))
        return card
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPreferences()
        return true
    }

    private func showPreferences() {
        if preferences == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: Preferences(guide: guide, updates: updates)))
            window.styleMask = [.titled, .closable]
            window.title = "DateCalendar"
            window.isReleasedWhenClosed = false
            window.center()
            preferences = window
        }
        NSApp.activate(ignoringOtherApps: true)
        preferences?.makeKeyAndOrderFront(nil)
    }
}

struct Preferences: View {
    let guide: AccessSetupController
    @ObservedObject var updates: UpdateController
    private let sourceURL = (Bundle.main.object(forInfoDictionaryKey: "DateCalendarSourceURL") as? String)
        .flatMap(URL.init(string:)) ?? URL(string: "https://github.com/aodjo/dateCalendar")!
    private let permissionName = PermissionLabel.name(for: ProcessInfo.processInfo.operatingSystemVersion)
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?
    @State private var trusted = AXIsProcessTrusted()
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("메뉴 막대의 날짜와 시간을 클릭하면 알림 센터 맨 위에 달력이 표시됩니다.").fixedSize(horizontal: false, vertical: true)
            if !trusted {
                Text("‘\(permissionName)’에서 DateCalendar를 켜세요. 목록에 없다면 설정 창 아래의 앱 아이콘을 위 목록으로 드래그하세요.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                Text("이미 켜져 있는데도 이 안내가 보이면 기존 항목을 − 버튼으로 제거하고 현재 앱을 다시 추가하세요.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("설정하기") {
                    error = guide.present() ? nil : "시스템 설정을 열 수 없습니다."
                }
                .buttonStyle(.borderedProminent)
            } else {
                Label("접근 허용됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            Text("아래쪽 위젯이 잘리면 달력 오른쪽의 ∧ 버튼을 눌러 알림 센터를 원래 위치로 돌릴 수 있습니다.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("로그인할 때 자동 실행", isOn: Binding(get: {
                status == .enabled || status == .requiresApproval
            }, set: { enabled in
                do {
                    if enabled { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                    error = nil
                } catch { self.error = error.localizedDescription }
                status = SMAppService.mainApp.status
            }))
            if status == .requiresApproval {
                Button("시스템 설정에서 로그인 항목 허용") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error { Text(error).foregroundStyle(.red) }
            Divider()
            HStack {
                Text("버전 \(updates.installed)").foregroundStyle(.secondary)
                Spacer()
                Button(updates.checking ? "확인 중…" : "업데이트 확인") {
                    updates.check(manual: true)
                }
                .disabled(updates.checking)
            }
            if let message = updates.message {
                Text(message).font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Button("DateCalendar 종료") { NSApp.terminate(nil) }
                Spacer()
                if let license = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
                    Button("GPL 3.0") { NSWorkspace.shared.open(license) }
                        .buttonStyle(.link)
                        .help("GNU GPL 버전 3 라이선스 전문 열기")
                }
                Link("소스 코드", destination: sourceURL)
            }
        }
        .lineLimit(nil)
        .frame(width: 310, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            trusted = AXIsProcessTrusted()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
            trusted = AXIsProcessTrusted()
        }
    }
}
