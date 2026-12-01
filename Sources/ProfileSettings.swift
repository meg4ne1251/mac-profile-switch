import AppKit

@MainActor
final class ProfileSettings: NSViewController, NSTextFieldDelegate {
    private var profiles: [ChromeProfile]
    private let appearance: ProfileAppearanceStore
    private let profilePicker = NSPopUpButton()
    private let position = NSTextField(labelWithString: "")
    private let moveUp = NSButton(title: "上へ", target: nil, action: nil)
    private let moveDown = NSButton(title: "下へ", target: nil, action: nil)
    private let alias = NSTextField()
    private let iconPicker = NSPopUpButton()
    private let chromeColor = NSButton(checkboxWithTitle: "Chrome の色を使う", target: nil, action: nil)
    private let colorWell = NSColorWell(style: .minimal)
    private let previewIcon = NSImageView()
    private let previewName = NSTextField(labelWithString: "")
    private let reset = NSButton(title: "既定に戻す", target: nil, action: nil)

    init(profiles: [ChromeProfile], appearance: ProfileAppearanceStore) {
        self.profiles = appearance.orderedProfiles(profiles)
        self.appearance = appearance
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("ProfileSettings requires a profile list.")
    }

    private var profile: ChromeProfile { profiles[profilePicker.indexOfSelectedItem] }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 285))
        profilePicker.target = self
        profilePicker.action = #selector(profileChanged)
        profilePicker.setAccessibilityLabel("Chrome プロファイル")
        populateProfilePicker(selecting: 0)

        for button in [moveUp, moveDown] {
            button.target = self
            button.action = #selector(moveProfile)
        }
        moveUp.tag = -1
        moveDown.tag = 1
        position.textColor = .secondaryLabelColor
        position.setAccessibilityLabel("一覧での位置")
        let orderControls = NSStackView(views: [moveUp, moveDown, position])
        orderControls.spacing = 8
        orderControls.alignment = .centerY

        alias.delegate = self
        alias.setAccessibilityLabel("表示名")

        for icon in ProfileIcon.allCases {
            iconPicker.addItem(withTitle: icon.label)
            iconPicker.lastItem?.image = NSImage(systemSymbolName: icon.rawValue, accessibilityDescription: nil)
        }
        iconPicker.target = self
        iconPicker.action = #selector(iconChanged)
        iconPicker.setAccessibilityLabel("アイコン")

        chromeColor.target = self
        chromeColor.action = #selector(colorSourceChanged)
        colorWell.target = self
        colorWell.action = #selector(colorChanged)
        colorWell.supportsAlpha = false
        colorWell.setAccessibilityLabel("プロファイルの色")

        reset.target = self
        reset.action = #selector(resetAppearance)
        previewName.lineBreakMode = .byTruncatingTail
        previewName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        previewIcon.setAccessibilityElement(false)

        let preview = NSStackView(views: [previewIcon, previewName])
        preview.spacing = 8
        preview.alignment = .centerY
        let colors = NSStackView(views: [chromeColor, colorWell])
        colors.spacing = 12
        colors.alignment = .centerY

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Chrome プロファイル"), profilePicker],
            [NSTextField(labelWithString: "表示順"), orderControls],
            [NSTextField(labelWithString: "表示名"), alias],
            [NSTextField(labelWithString: "アイコン"), iconPicker],
            [NSTextField(labelWithString: "色"), colors],
            [NSTextField(labelWithString: "プレビュー"), preview],
            [NSGridCell.emptyContentView, reset]
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.cell(for: reset)?.xPlacement = .leading
        grid.columnSpacing = 16
        grid.rowSpacing = 12
        grid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            grid.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            previewIcon.widthAnchor.constraint(equalToConstant: 20),
            previewIcon.heightAnchor.constraint(equalToConstant: 20)
        ])
        refresh()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        colorWell.deactivate()
    }

    func controlTextDidChange(_ notification: Notification) {
        appearance[profile.directory].alias = alias.stringValue
        updatePreview()
    }

    @objc private func profileChanged() {
        colorWell.deactivate()
        refresh()
    }

    @objc private func moveProfile(_ sender: NSButton) {
        let from = profilePicker.indexOfSelectedItem
        let to = from + sender.tag
        guard profiles.indices.contains(from), profiles.indices.contains(to) else { return }
        profiles.swapAt(from, to)
        appearance.saveOrder(profiles)
        populateProfilePicker(selecting: to)
        updateOrderControls()
    }

    private func populateProfilePicker(selecting index: Int) {
        let counts = Dictionary(grouping: profiles, by: \.name).mapValues(\.count)
        profilePicker.removeAllItems()
        profilePicker.addItems(withTitles: profiles.map(\.directory))
        for (index, profile) in profiles.enumerated() {
            profilePicker.item(at: index)?.title =
                counts[profile.name] == 1 ? profile.name : "\(profile.name)（\(profile.directory)）"
        }
        profilePicker.selectItem(at: index)
    }

    private func updateOrderControls() {
        let index = profilePicker.indexOfSelectedItem
        position.stringValue = "\(index + 1) / \(profiles.count)"
        moveUp.isEnabled = index > 0
        moveDown.isEnabled = index < profiles.count - 1
    }

    @objc private func iconChanged() {
        appearance[profile.directory].icon = ProfileIcon.allCases[iconPicker.indexOfSelectedItem]
        updatePreview()
    }

    @objc private func colorSourceChanged() {
        colorWell.deactivate()
        appearance[profile.directory].color = chromeColor.state == .on ? nil : ProfileAppearance.rgb(colorWell.color)
        updateColor()
        updatePreview()
    }

    @objc private func colorChanged() {
        if chromeColor.state == .off, let rgb = ProfileAppearance.rgb(colorWell.color) {
            appearance[profile.directory].color = rgb
            updatePreview()
        }
    }

    @objc private func resetAppearance() {
        colorWell.deactivate()
        appearance[profile.directory] = ProfileAppearance()
        refresh()
    }

    private func refresh() {
        let style = appearance[profile.directory]
        alias.placeholderString = profile.name
        alias.stringValue = style.alias
        iconPicker.selectItem(withTitle: style.icon.label)
        updateColor()
        updatePreview()
        updateOrderControls()
    }

    private func updateColor() {
        let style = appearance[profile.directory]
        chromeColor.state = style.color == nil ? .on : .off
        colorWell.isEnabled = style.color != nil
        colorWell.color = style.color(for: profile)
    }

    private func updatePreview() {
        let style = appearance[profile.directory]
        previewName.stringValue = style.name(for: profile)
        previewIcon.image = style.badge(for: profile)
        reset.isEnabled = style != ProfileAppearance()
    }
}
