import CoreGraphics
import Foundation

public enum ScreenKind: String, CaseIterable, Sendable, Comparable, Decodable {
    case laptop = "L"
    case horizontal = "H"
    case vertical = "V"

    public static func < (lhs: ScreenKind, rhs: ScreenKind) -> Bool {
        lhs.order < rhs.order
    }

    private var order: Int {
        switch self {
        case .laptop: return 0
        case .horizontal: return 1
        case .vertical: return 2
        }
    }
}

public struct ScreenName: Sendable, Equatable {
    public let kind: ScreenKind
    public let ordinal: Int?

    public init(kind: ScreenKind, ordinal: Int?) {
        self.kind = kind
        self.ordinal = ordinal
    }

    public var id: String { kind.rawValue + (ordinal.map(String.init) ?? "") }

    public static func names(for kinds: [ScreenKind]) -> [ScreenName] {
        let totals: [ScreenKind: Int] = Dictionary(grouping: kinds) { $0 }.mapValues(\.count)
        return kinds.enumerated().map { position, kind in
            let ordinal: Int = kinds.prefix(position + 1).filter { $0 == kind }.count
            return ScreenName(kind: kind, ordinal: (totals[kind] ?? 0) > 1 ? ordinal : nil)
        }
    }
}

public struct VersionScreen: Sendable, Equatable {
    public let kind: ScreenKind
    public let area: CGSize
    public let center: CGPoint
    public let mode: ScreenMode
    public let anchor: AppID?
    public let items: [ItemConfig]

    public init(
        kind: ScreenKind, area: CGSize, center: CGPoint, mode: ScreenMode = .desktop,
        anchor: AppID? = nil, items: [ItemConfig]
    ) {
        self.kind = kind
        self.area = area
        self.center = center
        self.mode = mode
        self.anchor = anchor
        self.items = items
    }
}

extension VersionScreen: Decodable {
    private enum Keys: String, CodingKey {
        case kind, area, center, mode, anchor, items
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        kind = try container.decode(ScreenKind.self, forKey: .kind)
        let area: [Double] = try container.decodeNumbers(forKey: .area, count: 2)
        self.area = CGSize(width: area[0], height: area[1])
        let center: [Double] = try container.decodeNumbers(forKey: .center, count: 2)
        self.center = CGPoint(x: center[0], y: center[1])
        mode = try container.decodeIfPresent(ScreenMode.self, forKey: .mode) ?? .desktop
        anchor = try container.decodeIfPresent(AppID.self, forKey: .anchor)
        items = try container.decodeIfPresent([ItemConfig].self, forKey: .items) ?? []
    }
}

public struct LayoutVersion: Sendable, Equatable {
    public let configuration: DisplayConfiguration
    public let editedAt: Date
    public let screens: [VersionScreen]
    public let uncheckedApps: [String]

    public init(
        configuration: DisplayConfiguration, editedAt: Date, screens: [VersionScreen],
        uncheckedApps: [String] = []
    ) {
        self.configuration = configuration
        self.editedAt = editedAt
        self.screens = screens
        self.uncheckedApps = uncheckedApps
    }

    public var screenNames: [ScreenName] { ScreenName.names(for: screens.map(\.kind)) }

    public var itemCount: Int { screens.reduce(0) { $0 + $1.items.count } }
}

extension LayoutVersion: Decodable {
    private enum Keys: String, CodingKey {
        case configuration, editedAt, screens, uncheckedApps
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let key: String = try container.decode(String.self, forKey: .configuration)
        guard let configuration = DisplayConfiguration(key: key) else {
            throw ConfigError.invalidConfiguration(key)
        }
        self.configuration = configuration
        let edited: String = try container.decode(String.self, forKey: .editedAt)
        guard let editedAt = EditedAt.date(from: edited) else {
            throw ConfigError.invalidDate(edited)
        }
        self.editedAt = editedAt
        screens = try container.decode([VersionScreen].self, forKey: .screens)
        uncheckedApps = try container.decodeIfPresent([String].self, forKey: .uncheckedApps) ?? []
    }
}

public enum EditedAt {
    public static func date(from text: String) -> Date? {
        try? Date.ISO8601FormatStyle().parse(text)
    }

    public static func text(from date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle())
    }
}

extension KeyedDecodingContainer {
    func decodeNumbers(forKey key: Key, count: Int) throws -> [Double] {
        let numbers: [Double] = try decode([Double].self, forKey: key)
        guard numbers.count == count else {
            throw ConfigError.wrongNumberCount(field: key.stringValue, expected: count)
        }
        return numbers
    }
}
