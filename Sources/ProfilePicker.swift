import AppKit

@MainActor
final class ProfilePicker: NSObject {
    enum Selection: Equatable {
        case profile(ChromeProfile)
        case settings
    }

    private let menu = NSMenu(title: "Chrome プロファイル")
    private let profiles: [ChromeProfile]
    private var selection: Selection?

    init(profiles: [ChromeProfile], appearance: ProfileAppearanceStore) {
        let profiles = appearance.orderedProfiles(profiles)
        self.profiles = profiles
        super.init()

        menu.showsStateColumn = false
        menu.autoenablesItems = false
        let names = profiles.map { appearance[$0.directory].name(for: $0) }
        let counts = Dictionary(grouping: names, by: { $0 }).mapValues(\.count)
        for (index, profile) in profiles.enumerated() {
            let name = names[index]
            let title = counts[name] == 1 ? name : "\(name)（\(profile.directory)）"
            let item = NSMenuItem(title: title, action: #selector(selectProfile), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.image = appearance[profile.directory].badge(for: profile)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "プロファイル設定…", action: #selector(selectSettings), keyEquivalent: "")
        settings.target = self
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        menu.addItem(settings)
    }

    func run(near pointer: NSPoint) -> Selection? {
        selection = nil
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        let position = screen.map { Self.menuPosition(near: pointer, size: menu.size, within: $0.visibleFrame) }
            ?? pointer

        NSApp.activate()
        let selected = menu.popUp(positioning: nil, at: position, in: nil)
        return selected ? selection : nil
    }

    // AppKit places the menu's top-left corner at the supplied screen point.
    static func menuPosition(near pointer: NSPoint, size: NSSize, within screen: NSRect) -> NSPoint {
        let gap: CGFloat = 8
        let right = pointer.x + gap
        let left = pointer.x - gap - size.width
        let rightmost = max(screen.minX, screen.maxX - size.width)
        let preferredX = right <= rightmost ? right : left
        let x = min(max(preferredX, screen.minX), rightmost)
        let lowestTop = min(screen.maxY, screen.minY + size.height)
        let y = min(max(pointer.y + 12, lowestTop), screen.maxY)
        return NSPoint(x: x, y: y)
    }

    @objc private func selectProfile(_ item: NSMenuItem) {
        selection = .profile(profiles[item.tag])
    }

    @objc private func selectSettings() {
        selection = .settings
    }
}
