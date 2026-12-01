import AppKit

@MainActor
final class ProfilePicker: NSObject {
    private let alert = NSAlert()
    private let menu = NSPopUpButton()
    private let openButton: NSButton
    private let profiles: [ChromeProfile]

    init(url: URL, profiles: [ChromeProfile]) {
        self.profiles = profiles
        openButton = alert.addButton(withTitle: "開く")
        super.init()

        alert.messageText = "Chrome プロファイルを選択"
        alert.icon = NSImage(systemSymbolName: "person.crop.circle", accessibilityDescription: nil)
        let cancelButton = alert.addButton(withTitle: "キャンセル")
        cancelButton.keyEquivalent = "\u{1b}"
        openButton.isEnabled = false

        let destination = NSTextField(labelWithString: url.absoluteString)
        destination.lineBreakMode = .byTruncatingMiddle
        destination.isSelectable = true
        destination.toolTip = url.absoluteString
        destination.textColor = .secondaryLabelColor

        menu.setAccessibilityLabel("Chrome プロファイル")
        menu.menu?.autoenablesItems = false
        menu.addItem(withTitle: "プロファイルを選択")
        menu.lastItem?.isEnabled = false
        let counts = Dictionary(grouping: profiles, by: \.name).mapValues(\.count)
        for index in profiles.indices {
            menu.addItem(withTitle: String(index))
        }
        for (index, profile) in profiles.enumerated() {
            menu.item(at: index + 1)?.title =
                counts[profile.name] == 1 ? profile.name : "\(profile.name)（\(profile.directory)）"
        }
        menu.selectItem(at: 0)
        menu.target = self
        menu.action = #selector(selectionChanged)

        let content = NSStackView(views: [destination, menu])
        content.frame = NSRect(x: 0, y: 0, width: 340, height: 58)
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 8
        destination.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        menu.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        alert.accessoryView = content
    }

    func run() -> ChromeProfile? {
        alert.layout()
        alert.window.initialFirstResponder = menu
        NSApp.activate()
        let response = alert.runModal()
        let index = menu.indexOfSelectedItem - 1
        guard response == .alertFirstButtonReturn, profiles.indices.contains(index) else { return nil }
        return profiles[index]
    }

    @objc private func selectionChanged() {
        openButton.isEnabled = menu.indexOfSelectedItem > 0
    }
}
