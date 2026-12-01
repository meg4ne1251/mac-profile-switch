import AppKit

@main
@MainActor
final class ProfileSwitchApp: NSObject, NSApplicationDelegate {
    private var pendingLinks: [URL] = []
    private var finishedLaunching = false
    private var presenting = false
    private var showSetup = false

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
        forwardLocalDocuments(urls.filter(\.isFileURL))
        pendingLinks.append(contentsOf: urls.filter(Chrome.isWebLink))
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
        DispatchQueue.main.async { self.presentNext() }
    }

    private func presentNext() {
        guard finishedLaunching, !presenting else { return }
        presenting = true
        defer { presenting = false }

        if pendingLinks.isEmpty {
            if showSetup {
                showSetup = false
                presentSetup()
            }
        } else {
            showSetup = false
            let url = pendingLinks.removeFirst()
            do {
                try selectProfile(for: url)
            } catch {
                presentError(error)
            }
        }

        if !pendingLinks.isEmpty || showSetup {
            schedulePresentation()
        }
    }

    private func selectProfile(for url: URL) throws {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Chrome.bundleIdentifier),
              let executable = Bundle(url: appURL)?.executableURL,
              FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw ChromeError.notInstalled
        }

        let chrome = Chrome(executable: executable)
        let profiles = try chrome.profiles()
        guard !profiles.isEmpty else { throw ChromeError.noProfiles }
        if let selection = ProfilePicker(url: url, profiles: profiles).run() {
            try chrome.open(url, in: selection)
        }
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

    private func presentSetup() {
        let alert = NSAlert()
        alert.messageText = "Mac Profile Switch"
        alert.informativeText = """
        「システム設定」→「デスクトップとDock」→「デフォルトのWebブラウザ」で Mac Profile Switch を選んでください。

        Slack や Discord でリンクをクリックすると、使用する Chrome プロファイルを選べます。
        """
        alert.addButton(withTitle: "閉じる")
        NSApp.activate()
        alert.runModal()
    }

    private func presentError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = error.localizedDescription
        if let suggestion = (error as? LocalizedError)?.recoverySuggestion {
            alert.informativeText = suggestion
        }
        alert.addButton(withTitle: "閉じる")
        NSApp.activate()
        alert.runModal()
    }
}
