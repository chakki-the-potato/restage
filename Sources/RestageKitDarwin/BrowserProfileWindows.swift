import CoreGraphics
import RestageKit

struct ProfileContext {
    let scope: ProfileScope
    let profiles: [BrowserProfile]

    static let unrestricted = ProfileContext(scope: .any, profiles: [])

    var directoryNeedingCommand: String? {
        guard case .only(let directory) = scope, profiles.count > 1 else { return nil }
        return directory
    }
}

@MainActor
enum BrowserProfileWindows {
    private static let privateMode = "private"
    private static let leadingFields = 7

    private struct ProfiledWindow {
        let window: BrowserWindow
        let frame: CGRect
        let name: String
        let isPrivate: Bool
    }

    static func context(for saved: String?, dialect: BrowserDialect) throws -> ProfileContext {
        guard let saved, dialect.hasProfiles else { return .unrestricted }
        switch BrowserProfileStore.read(dialect) {
        case .unavailable(let reason):
            throw EngineError.browserProfilesUnreadable(name: dialect.applicationName, reason: reason)
        case .known(let profiles):
            let scope: ProfileScope = BrowserProfiles.scope(saved: saved, known: profiles)
            if case .missing(let directory) = scope {
                throw EngineError.browserProfileMissing(
                    name: dialect.applicationName, profile: directory)
            }
            return ProfileContext(scope: scope, profiles: profiles)
        }
    }

    static func windows(
        in context: ProfileContext, dialect: BrowserDialect, pid: Int32
    ) throws -> [BrowserWindow] {
        guard case .only(let directory) = context.scope else {
            return try TabController.windows(dialect: dialect)
        }
        let raw: String = try AppleScriptRunner.run(
            dialect.readProfiledWindowsScript(), applicationName: dialect.applicationName)
        let titled: [TitledFrame] = try titledFrames(pid: pid)
        return parse(raw)
            .filter { candidate in
                !candidate.isPrivate
                    && BrowserProfiles.directory(
                        ofWindowAt: candidate.frame, named: candidate.name, among: titled,
                        browserName: dialect.applicationName, profiles: context.profiles)
                    == directory
            }
            .map(\.window)
    }

    static func withProfiles(
        _ windows: [CapturedBrowserWindow], dialect: BrowserDialect
    ) -> [CapturedBrowserWindow] {
        guard dialect.hasProfiles, case .known(let profiles) = BrowserProfileStore.read(dialect)
        else { return windows }
        let pid: Int32? = dialect.bundleID.flatMap {
            AppLauncher.runningApplication(bundleID: $0)?.processIdentifier
        }
        let titled: [TitledFrame] = pid.flatMap { try? titledFrames(pid: $0) } ?? []
        return windows.map { window in
            CapturedBrowserWindow(
                frame: window.frame, tabs: window.tabs, isPrivate: window.isPrivate,
                profile: BrowserProfiles.directory(
                    ofWindowAt: window.frame, named: nil, among: titled,
                    browserName: dialect.applicationName, profiles: profiles))
        }
    }

    private static func titledFrames(pid: Int32) throws -> [TitledFrame] {
        try AXWindow.windows(ofPID: pid).compactMap { window in
            guard let frame = window.currentFrame else { return nil }
            return TitledFrame(frame: frame, title: window.title ?? "")
        }
    }

    private static func parse(_ raw: String) -> [ProfiledWindow] {
        raw.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= leadingFields, let id = Int(fields[0]) else { return nil }
            let edges: [Double] = fields[2...5].compactMap {
                Double($0.trimmingCharacters(in: .whitespaces))
            }
            guard edges.count == 4 else { return nil }
            return ProfiledWindow(
                window: BrowserWindow(id: id, tabs: fields.dropFirst(leadingFields).map(TabController.tab)),
                frame: CGRect(
                    x: edges[0], y: edges[1], width: edges[2] - edges[0], height: edges[3] - edges[1]),
                name: String(fields[6]),
                isPrivate: fields[1] == privateMode)
        }
    }
}
