import Foundation
import Yams

public struct WorkspaceConfig: Decodable, Sendable, Equatable {
    public static let currentFormat = 2

    public let workspace: String
    public let hotkey: String?
    public let hideOthers: Bool
    public let autoArrange: Bool
    public let createdAt: Date?
    public let versions: [LayoutVersion]

    private enum Keys: String, CodingKey {
        case format, workspace, hotkey, hideOthers, autoArrange, createdAt, versions
    }

    public init(
        workspace: String, hotkey: String?, hideOthers: Bool, autoArrange: Bool = false,
        createdAt: Date? = nil, versions: [LayoutVersion]
    ) {
        self.workspace = workspace
        self.hotkey = hotkey
        self.hideOthers = hideOthers
        self.autoArrange = autoArrange
        self.createdAt = createdAt
        self.versions = versions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let format: Int? = try container.decodeIfPresent(Int.self, forKey: .format)
        guard format == Self.currentFormat else { throw ConfigError.outdatedFormat }
        workspace = try container.decode(String.self, forKey: .workspace)
        hotkey = try container.decodeIfPresent(String.self, forKey: .hotkey)
        hideOthers = try container.decodeIfPresent(Bool.self, forKey: .hideOthers) ?? false
        autoArrange = try container.decodeIfPresent(Bool.self, forKey: .autoArrange) ?? false
        if let created = try container.decodeIfPresent(String.self, forKey: .createdAt) {
            guard let date = EditedAt.date(from: created) else {
                throw ConfigError.invalidDate(created)
            }
            createdAt = date
        } else {
            createdAt = nil
        }
        versions = try container.decode([LayoutVersion].self, forKey: .versions)
    }

    public static func decode(yaml: String) throws -> WorkspaceConfig {
        do {
            return try YAMLDecoder().decode(WorkspaceConfig.self, from: yaml)
        } catch let error as ConfigError {
            throw error
        } catch {
            if case DecodingError.dataCorrupted(let context) = error,
               let cause = context.underlyingError as? ConfigError {
                throw cause
            }
            throw ConfigError.malformed(detail: String(describing: error))
        }
    }
}

public enum ScreenMode: String, Decodable, Sendable {
    case fullscreen
    case desktop
}

public struct RatioFrame: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(values: [Double]) {
        self.init(x: values[0], y: values[1], width: values[2], height: values[3])
    }

    public var values: [Double] { [x, y, width, height] }
}

public enum ItemConfig: Sendable, Equatable {
    case app(AppItem)
    case browser(BrowserItem)

    public var appID: AppID {
        switch self {
        case .app(let item): return item.app
        case .browser(let item): return item.app
        }
    }
}

public struct AppItem: Sendable, Equatable {
    public let app: AppID
    public let slot: Slot?
    public let frame: RatioFrame?
    public let title: String?
    public let open: String?
    public let fullscreen: Bool

    public var windowTitleHint: String? {
        if let title, !title.isEmpty { return title }
        return open.map { ($0 as NSString).lastPathComponent }
    }
}

public enum BrowserWindowMode: String, Decodable, Sendable {
    case separate
    case shared
    case existing
}

public struct BrowserItem: Sendable, Equatable {
    public let app: AppID
    public let window: BrowserWindowMode
    public let profile: String?
    public let slot: Slot?
    public let frame: RatioFrame?
    public let tabs: [String]
    public let fullscreen: Bool
}

extension ItemConfig: Decodable {
    private enum Keys: String, CodingKey {
        case type, app, cell, frame, tabs, window, profile, title, open, fullscreen
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let type = try container.decode(String.self, forKey: .type)
        let app = try container.decode(AppID.self, forKey: .app)
        let frame: RatioFrame? = try container.contains(.frame)
            ? RatioFrame(values: container.decodeNumbers(forKey: .frame, count: 4)) : nil

        switch type {
        case "app":
            let cell: Slot? = try container.decodeIfPresent(Slot.self, forKey: .cell)
            let slot: Slot? = cell ?? (frame == nil ? .full : nil)
            let title = try container.decodeIfPresent(String.self, forKey: .title)
            let open = try container.decodeIfPresent(String.self, forKey: .open)
            let fullscreen = try container.decodeIfPresent(Bool.self, forKey: .fullscreen) ?? false
            self = .app(AppItem(
                app: app, slot: slot, frame: frame, title: title, open: open,
                fullscreen: fullscreen))
        case "browser":
            let tabs = try container.decodeIfPresent([String].self, forKey: .tabs) ?? []
            let window = try container.decodeIfPresent(
                BrowserWindowMode.self, forKey: .window) ?? .existing
            let slot = try container.decodeIfPresent(Slot.self, forKey: .cell)
            let profile = try container.decodeIfPresent(String.self, forKey: .profile)
            let fullscreen = try container.decodeIfPresent(Bool.self, forKey: .fullscreen) ?? false
            self = .browser(
                BrowserItem(
                    app: app, window: window, profile: profile, slot: slot, frame: frame,
                    tabs: tabs, fullscreen: fullscreen))
        default:
            throw ConfigError.unknownItemType(type)
        }
    }
}

extension AppID: Decodable {}
extension Slot: Decodable {}
