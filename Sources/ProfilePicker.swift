import AppKit

@MainActor
final class ProfilePicker: NSObject {
    private let menu = NSMenu(title: "Chrome プロファイル")
    private let profiles: [ChromeProfile]
    private var selection: ChromeProfile?

    init(profiles: [ChromeProfile]) {
        self.profiles = profiles
        super.init()

        menu.showsStateColumn = false
        menu.autoenablesItems = false
        let counts = Dictionary(grouping: profiles, by: \.name).mapValues(\.count)
        for (index, profile) in profiles.enumerated() {
            let title = counts[profile.name] == 1 ? profile.name : "\(profile.name)（\(profile.directory)）"
            let item = NSMenuItem(title: title, action: #selector(selectProfile), keyEquivalent: "")
            item.target = self
            item.tag = index
            menu.addItem(item)
        }
    }

    func run(near pointer: NSPoint) -> ChromeProfile? {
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
        selection = profiles[item.tag]
    }
}
