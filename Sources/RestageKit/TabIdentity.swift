import Foundation

public struct OpenTab: Sendable, Equatable {
    public let url: String
    public let id: String?

    public init(url: String, id: String? = nil) {
        self.url = url
        self.id = id
    }
}

public struct ArrivedTab: Codable, Sendable, Equatable {
    public let app: String
    public let saved: String
    public let arrived: String
    public let tabID: String?
    public let session: String?

    public init(app: String, saved: String, arrived: String, tabID: String?, session: String?) {
        self.app = app
        self.saved = saved
        self.arrived = arrived
        self.tabID = tabID
        self.session = session
    }
}

public struct TabLookup: Sendable, Equatable {
    public let app: String
    public let session: String?
    public let arrivals: [ArrivedTab]

    public init(app: String, session: String? = nil, arrivals: [ArrivedTab] = []) {
        self.app = app
        self.session = session
        self.arrivals = arrivals
    }
}

public enum TabIdentity {
    private static let trackingNames: Set<String> = ["fbclid", "gclid", "usp", "si"]
    private static let trackingPrefix = "utm_"
    private static let youTubeTimeName = "t"
    private static let youTubeHosts: Set<String> = ["youtube.com", "youtu.be"]
    private static let routePrefixes: [String] = ["/", "!/"]
    private static let defaultPort = 80
    private static let securePort = 443

    struct Parts: Equatable {
        let scheme: String
        let host: String
        let port: Int
        let path: String
        let query: [String: Set<String>]
        let route: String?
    }

    public static func isSame(saved: String, current: String) -> Bool {
        guard let savedParts = parts(saved), let currentParts = parts(current) else {
            return trimmed(saved) == trimmed(current)
        }
        guard savedParts.scheme == currentParts.scheme, savedParts.host == currentParts.host,
              savedParts.port == currentParts.port, savedParts.path == currentParts.path
        else { return false }
        if savedParts.route != nil || currentParts.route != nil,
           (savedParts.route ?? "") != (currentParts.route ?? "") {
            return false
        }
        return savedParts.query.allSatisfy { name, values in currentParts.query[name] == values }
    }

    public static func matches(saved: String, tab: OpenTab, lookup: TabLookup) -> Bool {
        if isSame(saved: saved, current: tab.url) { return true }
        let savedKey: String = URLNormalizer.normalize(saved)
        return lookup.arrivals.contains { record in
            guard ItemPairing.sameApp(record.app, lookup.app),
                  URLNormalizer.normalize(record.saved) == savedKey,
                  isSame(saved: record.arrived, current: tab.url) else { return false }
            if sharesPath(record.saved, record.arrived) { return true }
            guard let tabID = record.tabID, let session = record.session else { return false }
            return tabID == tab.id && session == lookup.session
        }
    }

    public static func sharesPath(_ lhs: String, _ rhs: String) -> Bool {
        guard let left = parts(lhs), let right = parts(rhs) else { return trimmed(lhs) == trimmed(rhs) }
        return left.scheme == right.scheme && left.host == right.host && left.port == right.port
            && left.path == right.path
    }

    static func parts(_ raw: String) -> Parts? {
        guard let components = URLComponents(string: trimmed(raw)),
              let scheme = components.scheme?.lowercased() else { return nil }
        let host: String = strippedWWW(components.percentEncodedHost?.lowercased() ?? "")
        let port: Int = components.port ?? defaultPort
        return Parts(
            scheme: scheme == "https" ? "http" : scheme,
            host: host,
            port: port == securePort ? defaultPort : port,
            path: comparablePath(components.percentEncodedPath),
            query: query(components.percentEncodedQuery, host: host),
            route: route(components.percentEncodedFragment))
    }

    private static func trimmed(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func strippedWWW(_ host: String) -> String {
        host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func comparablePath(_ encoded: String) -> String {
        var path: String = encoded.removingPercentEncoding ?? encoded
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }

    private static func route(_ encodedFragment: String?) -> String? {
        guard let fragment = encodedFragment,
              routePrefixes.contains(where: { fragment.hasPrefix($0) }) else { return nil }
        return comparablePath(fragment)
    }

    private static func query(_ encoded: String?, host: String) -> [String: Set<String>] {
        guard let encoded, !encoded.isEmpty else { return [:] }
        var result: [String: Set<String>] = [:]
        for pair in encoded.split(separator: "&", omittingEmptySubsequences: true) {
            let fields = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name: String = decoded(fields[0])
            guard !isTracking(name, host: host) else { continue }
            let value: String = fields.count > 1 ? decoded(fields[1]) : ""
            result[name, default: []].insert(value)
        }
        return result
    }

    private static func decoded(_ raw: Substring) -> String {
        let spaced: String = raw.replacingOccurrences(of: "+", with: " ")
        return spaced.removingPercentEncoding ?? spaced
    }

    private static func isTracking(_ name: String, host: String) -> Bool {
        let lowered: String = name.lowercased()
        if lowered.hasPrefix(trackingPrefix) || trackingNames.contains(lowered) { return true }
        return lowered == youTubeTimeName && isYouTube(host)
    }

    private static func isYouTube(_ host: String) -> Bool {
        youTubeHosts.contains(host) || youTubeHosts.contains { host.hasSuffix("." + $0) }
    }
}
