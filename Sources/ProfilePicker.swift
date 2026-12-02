import AppKit

@MainActor
final class ProfilePicker: NSObject, NSMenuDelegate {
    enum Selection: Equatable {
        case profile(ChromeProfile)
        case settings
    }

    private let menu = NSMenu(title: "Chrome プロファイル")
    private var selection: Selection?
    private weak var highlightedRow: ProfileMenuRow?

    init(profiles: [ChromeProfile], appearance: ProfileAppearanceStore) {
        let profiles = appearance.orderedProfiles(profiles)
        super.init()

        menu.delegate = self
        menu.showsStateColumn = false
        menu.autoenablesItems = false
        let names = profiles.map { appearance[$0.directory].name(for: $0) }
        let counts = Dictionary(grouping: names, by: { $0 }).mapValues(\.count)
        for (index, profile) in profiles.enumerated() {
            let name = names[index]
            let title = counts[name] == 1 ? name : "\(name)（\(profile.directory)）"
            let row = ProfileMenuRow(title: title, badge: appearance[profile.directory].badge(for: profile)) { [weak self] in
                self?.choose(profile)
            }
            let item = NSMenuItem(title: title, action: #selector(ProfileMenuRow.select), keyEquivalent: "")
            item.target = row
            item.view = row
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
        menu.popUp(positioning: nil, at: position, in: nil)
        return selection
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        highlightedRow?.isHighlighted = false
        highlightedRow = item?.view as? ProfileMenuRow
        highlightedRow?.isHighlighted = true
    }

    func menuDidClose(_ menu: NSMenu) {
        highlightedRow?.isHighlighted = false
        highlightedRow = nil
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

    private func choose(_ profile: ChromeProfile) {
        selection = .profile(profile)
        // A standard menu item waits for AppKit's selection animation before dispatching its action.
        menu.cancelTrackingWithoutAnimation()
    }

    @objc private func selectSettings() {
        selection = .settings
    }
}

@MainActor
private final class ProfileMenuRow: NSView {
    private static let horizontalPadding: CGFloat = 12
    private static let spacing: CGFloat = 6

    private let title: String
    private let badge: NSImage
    private let font = NSFont.menuFont(ofSize: 0)
    private let onSelect: () -> Void

    var isHighlighted = false {
        didSet { needsDisplay = true }
    }

    init(title: String, badge: NSImage, onSelect: @escaping () -> Void) {
        self.title = title
        self.badge = badge
        self.onSelect = onSelect
        let titleWidth = (title as NSString).size(withAttributes: [.font: font]).width
        let width = titleWidth.rounded(.up) + badge.size.width + Self.spacing + 2 * Self.horizontalPadding
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 24))
        autoresizingMask = [.width]
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override var acceptsFirstResponder: Bool { true }

    @objc func select() {
        onSelect()
    }

    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case "\r", "\u{3}", " ":
            select()
        default:
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHighlighted {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 0), xRadius: 4, yRadius: 4).fill()
        }

        let badgeRect = NSRect(x: Self.horizontalPadding, y: (bounds.height - badge.size.height) / 2,
                               width: badge.size.width, height: badge.size.height)
        badge.draw(in: badgeRect)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: isHighlighted ? NSColor.selectedMenuItemTextColor : NSColor.labelColor,
            .paragraphStyle: paragraph
        ]
        let textHeight = (title as NSString).size(withAttributes: attributes).height.rounded(.up)
        let textX = badgeRect.maxX + Self.spacing
        let textRect = NSRect(x: textX, y: (bounds.height - textHeight) / 2,
                              width: max(0, bounds.width - textX - Self.horizontalPadding), height: textHeight)
        (title as NSString).draw(in: textRect, withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        select()
    }
}
