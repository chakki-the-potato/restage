import Foundation

public struct RestageState: Codable, Sendable, Equatable {
    public var arrivedTabs: [ArrivedTab]
    public var lastUse: [String: Date]

    public init(arrivedTabs: [ArrivedTab] = [], lastUse: [String: Date] = [:]) {
        self.arrivedTabs = arrivedTabs
        self.lastUse = lastUse
    }

    private enum CodingKeys: String, CodingKey {
        case arrivedTabs, lastUse
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        arrivedTabs = try container.decodeIfPresent([ArrivedTab].self, forKey: .arrivedTabs) ?? []
        lastUse = try container.decodeIfPresent([String: Date].self, forKey: .lastUse) ?? [:]
    }

    public func using(_ setting: String, at date: Date) -> RestageState {
        var result = self
        result.lastUse[setting] = date
        return result
    }

    public func forgetting(_ setting: String) -> RestageState {
        var result = self
        result.lastUse[setting] = nil
        return result
    }

    public func renaming(_ setting: String, to newName: String) -> RestageState {
        var result = self
        result.lastUse[newName] = result.lastUse.removeValue(forKey: setting)
        return result
    }

    public func recording(_ arrival: ArrivedTab) -> RestageState {
        var result = self
        result.arrivedTabs.removeAll { existing in
            ItemPairing.sameApp(existing.app, arrival.app)
                && URLNormalizer.normalize(existing.saved) == URLNormalizer.normalize(arrival.saved)
        }
        if !TabIdentity.isSame(saved: arrival.saved, current: arrival.arrived) {
            result.arrivedTabs.append(arrival)
        }
        return result
    }
}

public enum RestageStateError: Error, CustomStringConvertible, Equatable {
    case unreadable(path: String, reason: String)
    case unwritable(path: String, reason: String)

    public var description: String {
        switch self {
        case .unreadable(let path, let reason):
            return L10n.string("error.state.unreadable", path, reason)
        case .unwritable(let path, let reason):
            return L10n.string("error.state.unwritable", path, reason)
        }
    }
}

public struct RestageStateStore: Sendable {
    private static let directoryName = "restage"
    private static let fileName = "state.json"

    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func standard() -> RestageStateStore {
        let support: URL = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return RestageStateStore(
            fileURL: support.appendingPathComponent(directoryName, isDirectory: true)
                .appendingPathComponent(fileName))
    }

    public func load() throws -> RestageState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return RestageState() }
        do {
            let data: Data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode(RestageState.self, from: data)
        } catch {
            throw RestageStateError.unreadable(path: fileURL.path, reason: String(describing: error))
        }
    }

    public func save(_ state: RestageState) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(state).write(to: fileURL, options: .atomic)
        } catch {
            throw RestageStateError.unwritable(path: fileURL.path, reason: String(describing: error))
        }
    }

    public func update(_ change: (RestageState) -> RestageState) throws {
        try save(change(try load()))
    }
}
