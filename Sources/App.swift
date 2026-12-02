import AppKit

@main
@MainActor
final class ProfileSwitchApp: NSObject, NSApplicationDelegate {
    private struct PendingLink {
        let url: URL
        let pointer: NSPoint
    }

    private static let webSchemes = ["http", "https"]
    private var pendingLinks: [PendingLink] = []
    private var finishedLaunching = false
    private var presenting = false
    private var showSetup = false
    private var authorizedChromeDirectory: URL?
    private let profileAppearance = ProfileAppearanceStore()
    private var profileSettingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = ProfileSwitchApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        finishedLaunching = true
        schedulePresentation()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let pointer = NSEvent.mouseLocation
        forwardLocalDocuments(urls.filter(\.isFileURL))
        pendingLinks.append(contentsOf: urls.filter(Chrome.isWebLink).map { PendingLink(url: $0, pointer: pointer) })
        schedulePresentation()
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        let accepted = forwardLocalDocuments(filenames.map { URL(fileURLWithPath: $0) })
        sender.reply(toOpenOrPrint: accepted ? .success : .failure)
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        showSetup = true
        schedulePresentation()
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows, !presenting, pendingLinks.isEmpty {
            showSetup = true
            schedulePresentation()
        }
        return false
    }

    private func schedulePresentation() {
        // Let AppKit complete delivery of the open event before entering a modal loop.
        Task { await presentNext() }
    }

    private func presentNext() async {
        guard finishedLaunching, !presenting else { return }
        presenting = true
        defer { presenting = false }

        if pendingLinks.isEmpty {
            if showSetup {
                showSetup = false
                await presentSetup()
            }
        } else {
            showSetup = false
            let link = pendingLinks.removeFirst()
            do {
                try await selectProfile(for: link)
            } catch {
                presentError(error)
            }
        }

        if !pendingLinks.isEmpty || showSetup {
            schedulePresentation()
        }
    }

    private func selectProfile(for link: PendingLink) async throws {
        try await withChromeProfiles { chrome, profiles in
            switch ProfilePicker(profiles: profiles, appearance: profileAppearance).run(near: link.pointer) {
            case .profile(let profile):
                let running = try await Task.detached(priority: .userInitiated) {
                    try chrome.open(link.url, in: profile)
                }.value
                if let running, NSApp.isActive {
                    NSApp.yieldActivation(to: running)
                    running.activate()
                }
            case .settings:
                openProfileSettings(profiles)
            case nil:
                break
            }
        }
    }

    private func withChromeProfiles(_ use: (Chrome, [ChromeProfile]) async throws -> Void) async throws {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Chrome.bundleIdentifier),
              let executable = Bundle(url: appURL)?.executableURL,
              FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw ChromeError.notInstalled
        }

        var chrome = Chrome(executable: executable)
        if let directory = authorizedChromeDirectory {
            chrome.dataDirectory = directory
        }

        do {
            try await readProfiles(using: chrome, use)
        } catch ChromeError.profileAccessDenied {
            authorizedChromeDirectory = nil
            guard let directory = requestChromeDirectory() else { return }
            chrome.dataDirectory = directory
            try await readProfiles(using: chrome, use)
            authorizedChromeDirectory = directory
        }
    }

    private func readProfiles(using chrome: Chrome, _ use: (Chrome, [ChromeProfile]) async throws -> Void) async throws {
        let accessed = chrome.dataDirectory.startAccessingSecurityScopedResource()
        defer {
            if accessed { chrome.dataDirectory.stopAccessingSecurityScopedResource() }
        }

        let profiles = try chrome.profiles()
        guard !profiles.isEmpty else { throw ChromeError.noProfiles }
        try await use(chrome, profiles)
    }

    private func openProfileSettings(_ profiles: [ChromeProfile]) {
        if let window = profileSettingsWindow, window.isVisible {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }

        let settings = ProfileSettings(profiles: profiles, appearance: profileAppearance)
        let window = NSWindow(contentViewController: settings)
        window.title = "プロファイル設定"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        profileSettingsWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func showProfileSettings() async {
        do {
            try await withChromeProfiles { _, profiles in openProfileSettings(profiles) }
        } catch {
            presentError(error)
        }
    }

    private func requestChromeDirectory() -> URL? {
        let expected = Chrome.standardDataDirectory.standardizedFileURL
        let panel = NSOpenPanel()
        panel.title = "Chrome のプロファイルにアクセス"
        panel.message = "プロファイル一覧を読み込むため、Chrome フォルダを選択してください。"
        panel.prompt = "Chrome フォルダを許可"
        panel.directoryURL = expected
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let directory = panel.url else { return nil }
        guard directory.standardizedFileURL.path == expected.path else {
            showMessage("Chrome フォルダを選択してください",
                        detail: "リンクを開き直し、次のフォルダを選択してください。\n\n\(expected.path)",
                        style: .warning)
            return nil
        }
        return directory
    }

    @discardableResult
    private func forwardLocalDocuments(_ files: [URL]) -> Bool {
        // The HTML association makes the app eligible as a default browser.
        // Keep local document opens on Chrome's normal path.
        guard !files.isEmpty,
              let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Chrome.bundleIdentifier) else {
            return false
        }
        NSWorkspace.shared.open(
            files, withApplicationAt: chrome, configuration: NSWorkspace.OpenConfiguration(),
            completionHandler: nil
        )
        return true
    }

    private func isDefaultHandler(for scheme: String) -> Bool {
        guard let url = URL(string: "\(scheme)://example.invalid"),
              let handler = NSWorkspace.shared.urlForApplication(toOpen: url) else {
            return false
        }
        return Bundle(url: handler)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }

    private func presentSetup() async {
        if Self.webSchemes.allSatisfy({ isDefaultHandler(for: $0) }) {
            await showProfileSettings()
            return
        }

        let alert = NSAlert()
        alert.messageText = "Mac Profile Switch"
        alert.informativeText = "既定のブラウザに設定すると、Slack や Discord のリンクを開くときに Chrome プロファイルを選べます。"
        alert.addButton(withTitle: "既定のブラウザに設定")
        let cancel = alert.addButton(withTitle: "キャンセル")
        cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "プロファイル設定…")
        NSApp.activate()
        let response = alert.runModal()
        if response == .alertThirdButtonReturn {
            await showProfileSettings()
        }
        guard response == .alertFirstButtonReturn else { return }

        do {
            for scheme in Self.webSchemes where !isDefaultHandler(for: scheme) {
                try await NSWorkspace.shared.setDefaultApplication(
                    at: Bundle.main.bundleURL, toOpenURLsWithScheme: scheme
                )
            }
        } catch {
            let error = error as NSError
            if (error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError) ||
                (error.domain == NSOSStatusErrorDomain && error.code == -128) {
                return
            }
            showMessage("既定のブラウザを変更できませんでした", detail: error.localizedDescription)
            return
        }

        if Self.webSchemes.allSatisfy({ isDefaultHandler(for: $0) }) {
            showMessage("既定のブラウザに設定しました",
                        detail: "Slack や Discord のリンクから Chrome プロファイルを選べます。")
        } else {
            showMessage("既定のブラウザの変更を確認できませんでした",
                        detail: "Mac Profile Switch を開き、もう一度設定してください。")
        }
    }

    private func presentError(_ error: Error) {
        showMessage(error.localizedDescription,
                    detail: (error as? LocalizedError)?.recoverySuggestion ?? "",
                    style: .warning)
    }

    private func showMessage(_ message: String, detail: String, style: NSAlert.Style = .informational) {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: "閉じる")
        NSApp.activate()
        alert.runModal()
    }
}
