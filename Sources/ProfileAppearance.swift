import AppKit

enum ProfileIcon: String, CaseIterable, Codable {
    case person = "person.fill"
    case work = "briefcase.fill"
    case home = "house.fill"
    case school = "graduationcap.fill"
    case code = "chevron.left.forwardslash.chevron.right"
    case games = "gamecontroller.fill"
    case travel = "airplane"
    case star = "star.fill"
    case heart = "heart.fill"
    case globe = "globe"

    var label: String {
        switch self {
        case .person: "人物"
        case .work: "仕事"
        case .home: "自宅"
        case .school: "学習"
        case .code: "コード"
        case .games: "ゲーム"
        case .travel: "旅行"
        case .star: "星"
        case .heart: "ハート"
        case .globe: "地球"
        }
    }
}

struct ProfileAppearance: Codable, Equatable {
    var alias = ""
    var icon: ProfileIcon = .person
    var color: UInt32?

    func name(for profile: ChromeProfile) -> String {
        let name = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? profile.name : name
    }

    func color(for profile: ChromeProfile) -> NSColor {
        if let rgb = color ?? profile.color {
            return NSColor(
                srgbRed: CGFloat((rgb >> 16) & 0xff) / 255,
                green: CGFloat((rgb >> 8) & 0xff) / 255,
                blue: CGFloat(rgb & 0xff) / 255,
                alpha: 1
            )
        }
        return .systemGray
    }

    static func rgb(_ color: NSColor) -> UInt32? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ component: CGFloat) -> UInt32 {
            UInt32((min(max(component, 0), 1) * 255).rounded())
        }
        let red = byte(rgb.redComponent)
        let green = byte(rgb.greenComponent)
        let blue = byte(rgb.blueComponent)
        return (red << 16) | (green << 8) | blue
    }

    @MainActor
    func badge(for profile: ChromeProfile) -> NSImage {
        let fill = color(for: profile)
        let rgb = fill.usingColorSpace(.sRGB) ?? .gray
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent)
            + 0.0722 * linear(rgb.blueComponent)
        let foreground: NSColor = luminance > 0.179 ? .black : .white
        let config = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            .applying(.init(paletteColors: [foreground]))
        let symbol = NSImage(systemSymbolName: icon.rawValue, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)

        return NSImage(size: NSSize(width: 20, height: 20), flipped: false) { bounds in
            fill.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5).fill()
            if let symbol {
                let rect = NSRect(x: bounds.midX - symbol.size.width / 2,
                                  y: bounds.midY - symbol.size.height / 2,
                                  width: symbol.size.width, height: symbol.size.height)
                symbol.draw(in: rect)
            }
            return true
        }
    }
}

@MainActor
final class ProfileAppearanceStore {
    private static let key = "chromeProfileAppearance"
    private static let orderKey = "chromeProfileDisplayOrder"
    private let defaults: UserDefaults
    private var entries: [String: ProfileAppearance]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: ProfileAppearance].self, from: $0) } ?? [:]
    }

    subscript(directory: String) -> ProfileAppearance {
        get { entries[directory] ?? ProfileAppearance() }
        set {
            entries[directory] = newValue == ProfileAppearance() ? nil : newValue
            defaults.set(try? JSONEncoder().encode(entries), forKey: Self.key)
        }
    }

    func orderedProfiles(_ profiles: [ChromeProfile]) -> [ChromeProfile] {
        let order = defaults.stringArray(forKey: Self.orderKey) ?? []
        var remaining = Dictionary(uniqueKeysWithValues: profiles.map { ($0.directory, $0) })
        let arranged = order.compactMap { remaining.removeValue(forKey: $0) }
        return arranged + profiles.filter { remaining[$0.directory] != nil }
    }

    func saveOrder(_ profiles: [ChromeProfile]) {
        defaults.set(profiles.map(\.directory), forKey: Self.orderKey)
    }
}
