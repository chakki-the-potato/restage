import CoreGraphics
import Foundation

public struct BrowserProfile: Sendable, Equatable {
    public let directory: String
    public let name: String

    public init(directory: String, name: String) {
        self.directory = directory
        self.name = name
    }
}

public struct TitledFrame: Sendable, Equatable {
    public let frame: CGRect
    public let title: String

    public init(frame: CGRect, title: String) {
        self.frame = frame
        self.title = title
    }
}

public enum ProfileScope: Sendable, Equatable {
    case any
    case only(String)
    case missing(String)
}

public enum BrowserProfiles {
    public static let frameTolerance: CGFloat = 2

    public static let defaultDirectory = "Default"

    private static let titleSeparator = " - "

    private struct LocalState: Decodable {
        let profile: Section

        struct Section: Decodable {
            let infoCache: [String: Entry]

            enum CodingKeys: String, CodingKey {
                case infoCache = "info_cache"
            }
        }

        struct Entry: Decodable {
            let name: String
        }
    }

    public static func parseLocalState(_ data: Data) throws -> [BrowserProfile] {
        let state: LocalState = try JSONDecoder().decode(LocalState.self, from: data)
        return state.profile.infoCache
            .map { directory, entry in BrowserProfile(directory: directory, name: entry.name) }
            .sorted { $0.directory < $1.directory }
    }

    public static func scope(saved: String?, known: [BrowserProfile]) -> ProfileScope {
        guard let saved else { return .any }
        return known.contains { $0.directory == saved } ? .only(saved) : .missing(saved)
    }

    public static func directory(
        ofWindowTitled title: String, browserName: String, profiles: [BrowserProfile]
    ) -> String? {
        if profiles.count == 1 { return profiles[0].directory }
        let named: BrowserProfile? = profiles
            .filter { endsWithBrowser(title, browserName: browserName, then: $0.name) }
            .max { $0.name.count < $1.name.count }
        if let named { return named.directory }
        return profiles.first { $0.directory == defaultDirectory }?.directory
    }

    private static func endsWithBrowser(
        _ title: String, browserName: String, then profileName: String
    ) -> Bool {
        let suffix: String = titleSeparator + profileName
        guard title.hasSuffix(suffix) else { return false }
        let head: String = String(title.dropLast(suffix.count))
        let label: String = head.components(separatedBy: titleSeparator).last ?? head
        return !label.isEmpty && (browserName == label || browserName.hasSuffix(" " + label))
    }

    public static func directory(
        ofWindowAt frame: CGRect, named name: String?, among windows: [TitledFrame],
        browserName: String, profiles: [BrowserProfile]
    ) -> String? {
        if profiles.count == 1 { return profiles[0].directory }
        let sameFrame: [TitledFrame] = windows.filter { window in
            abs(window.frame.minX - frame.minX) <= frameTolerance
                && abs(window.frame.minY - frame.minY) <= frameTolerance
                && abs(window.frame.width - frame.width) <= frameTolerance
                && abs(window.frame.height - frame.height) <= frameTolerance
        }
        let named: [TitledFrame] = name.map { name in
            sameFrame.filter { !name.isEmpty && $0.title.hasPrefix(name) }
        } ?? []
        let candidates: [TitledFrame] = named.isEmpty ? sameFrame : named
        let directories: Set<String> = Set(candidates.compactMap {
            directory(ofWindowTitled: $0.title, browserName: browserName, profiles: profiles)
        })
        return directories.count == 1 ? directories.first : nil
    }
}
