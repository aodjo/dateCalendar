// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

struct AppRelease: Decodable, Sendable {
    struct Asset: Decodable {
        let name: String
        let state: String
    }

    let tagName: String
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    var version: String { String(tagName.dropFirst()) }
    var page: URL { URL(string: "https://github.com/aodjo/dateCalendar/releases/tag/\(tagName)")! }

    // Release pages also contain instructions for first-time installs. Keep
    // the popup focused on changes and the upgrade command below them.
    var notes: String {
        var installation = false
        return (body ?? "").components(separatedBy: .newlines).compactMap { line -> String? in
            if line.hasPrefix("## ") { installation = line == "## Homebrew 설치" }
            if installation || line.hasPrefix("```") { return nil }
            if line.hasPrefix("## ") { return String(line.dropFirst(3)) }
            if line.hasPrefix("- ") || line.hasPrefix("* ") { return "• " + line.dropFirst(2) }
            return line
        }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func components(_ version: String) throws -> [Int] {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { throw URLError(.cannotParseResponse) }
        var numbers = try parts.map { part in
            guard part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part)
            else { throw URLError(.cannotParseResponse) }
            return number
        }
        if numbers.count == 2 { numbers.append(0) }
        return numbers
    }

    static func update(in data: Data, installed: String) throws -> AppRelease? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(AppRelease.self, from: data)
        guard !release.draft, !release.prerelease, release.tagName.hasPrefix("v"),
              release.assets.contains(where: { $0.name == "DateCalendar-macOS.zip" && $0.state == "uploaded" })
        else { throw URLError(.resourceUnavailable) }
        let current = try components(installed)
        let latest = try components(release.version)
        return current.lexicographicallyPrecedes(latest) ? release : nil
    }

    static func fetch(installed: String) async throws -> AppRelease? {
        let url = URL(string: "https://api.github.com/repos/aodjo/dateCalendar/releases/latest")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("DateCalendar/\(installed)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try update(in: data, installed: installed)
    }
}

@MainActor
final class UpdateController: ObservableObject {
    let installed: String
    @Published private(set) var checking = false
    @Published private(set) var message: String?
    private let defaults: UserDefaults
    private var timer: Timer?
    private var window: NSWindow?

    init(installed: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
         defaults: UserDefaults = .standard) {
        self.installed = installed
        self.defaults = defaults
    }

    func start() {
        guard timer == nil, !installed.isEmpty else { return }
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer?.tolerance = 300
    }

    func shouldPrompt(version: String, manual: Bool, now: Date) -> Bool {
        guard !manual, defaults.string(forKey: "update.lastVersion") == version,
              let last = defaults.object(forKey: "update.lastShown") as? Date else { return true }
        return !(0..<(24 * 3600)).contains(now.timeIntervalSince(last))
    }

    func check(manual: Bool = false) {
        guard !checking else { return }
        if let window, window.isVisible {
            if manual { window.makeKeyAndOrderFront(nil) }
            return
        }
        checking = true
        message = nil
        Task {
            defer { checking = false }
            do {
                guard let release = try await AppRelease.fetch(installed: installed) else {
                    if manual { message = "최신 버전입니다." }
                    return
                }
                let now = Date()
                guard shouldPrompt(version: release.version, manual: manual, now: now) else { return }
                present(release, manual: manual)
                defaults.set(release.version, forKey: "update.lastVersion")
                defaults.set(now, forKey: "update.lastShown")
            } catch {
                if manual { message = "업데이트를 확인하지 못했습니다. 잠시 후 다시 시도하세요." }
            }
        }
    }

    private func present(_ release: AppRelease, manual: Bool) {
        let view = UpdateNotice(installed: installed, release: release) { [weak self] in
            self?.window?.close()
        }
        let notice = NSWindow(contentViewController: NSHostingController(rootView: view))
        notice.styleMask = [.titled, .closable]
        notice.title = "DateCalendar 업데이트"
        notice.isReleasedWhenClosed = false
        notice.center()
        window = notice
        // A scheduled check should not take keyboard focus from another app.
        if manual { notice.makeKeyAndOrderFront(nil) }
        else { notice.orderFrontRegardless() }
    }
}

private struct UpdateNotice: View {
    let installed: String
    let release: AppRelease
    let close: () -> Void
    @State private var copied = false
    @State private var openFailed = false
    private let command = "brew upgrade --cask aodjo/tap/datecalendar"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text("새 버전이 있습니다").font(.title2.bold())
                    Text("DateCalendar \(installed) → \(release.version)").foregroundStyle(.secondary)
                }
            }
            let notes = release.notes
            if !notes.isEmpty {
                ScrollView {
                    Text(verbatim: notes).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 154)
                .padding(12)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Homebrew로 설치했다면 터미널에서 실행하세요.").font(.callout)
                HStack {
                    Text(verbatim: command).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    Button {
                        let board = NSPasteboard.general
                        board.clearContents()
                        copied = board.setString(command, forType: .string)
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }.help(copied ? "복사됨" : "명령어 복사").accessibilityLabel("명령어 복사")
                }
            }
            if openFailed { Text("릴리스 페이지를 열지 못했습니다.").foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("나중에", action: close).keyboardShortcut(.cancelAction)
                Button("GitHub 릴리스 열기") {
                    if NSWorkspace.shared.open(release.page) { close() }
                    else { openFailed = true }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 438)
        .fixedSize(horizontal: false, vertical: true)
    }
}
