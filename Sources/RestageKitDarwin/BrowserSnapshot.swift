import CoreGraphics
import Foundation
import RestageKit

public struct CapturedBrowserWindow: Sendable, Equatable {
    public let frame: CGRect
    public let tabs: [String]
    public let isPrivate: Bool
    public let profile: String?

    public init(frame: CGRect, tabs: [String], isPrivate: Bool = false, profile: String? = nil) {
        self.frame = frame
        self.tabs = tabs
        self.isPrivate = isPrivate
        self.profile = profile
    }
}

@MainActor
public enum BrowserSnapshot {
    public nonisolated static let defaultTolerance: CGFloat = 2

    private nonisolated static let privateMode = "private"

    public static func windows(of app: AppID) throws -> [CapturedBrowserWindow] {
        let dialect = try BrowserDialect.forApp(app)
        let raw = try AppleScriptRunner.run(
            dialect.readWindowGeometryScript(), applicationName: dialect.applicationName)
        return BrowserProfileWindows.withProfiles(parse(raw), dialect: dialect)
    }

    public nonisolated static func index(
        matching frame: CGRect, in windows: [CapturedBrowserWindow],
        tolerance: CGFloat = defaultTolerance
    ) -> Int? {
        windows.firstIndex { candidate in
            abs(candidate.frame.minX - frame.minX) <= tolerance
                && abs(candidate.frame.minY - frame.minY) <= tolerance
                && abs(candidate.frame.width - frame.width) <= tolerance
                && abs(candidate.frame.height - frame.height) <= tolerance
        }
    }

    public static func isBrowser(_ app: AppID) -> Bool {
        (try? BrowserDialect.forApp(app)) != nil
    }

    nonisolated static func parse(_ raw: String) -> [CapturedBrowserWindow] {
        raw.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 5 else { return nil }
            let edges = fields.prefix(4).compactMap {
                Double($0.trimmingCharacters(in: .whitespaces))
            }
            guard edges.count == 4 else { return nil }
            let frame = CGRect(
                x: edges[0], y: edges[1],
                width: edges[2] - edges[0], height: edges[3] - edges[1])
            return CapturedBrowserWindow(
                frame: frame, tabs: fields.dropFirst(5).map(String.init),
                isPrivate: fields[4] == privateMode)
        }
    }
}
