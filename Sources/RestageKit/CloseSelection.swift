public enum CloseSelection {
    public static let finderBundleID = "com.apple.finder"

    private static let titleLimit = 24

    public struct Candidate: Sendable, Equatable {
        public let app: String
        public let bundleID: String
        public let title: String

        public init(app: String, bundleID: String, title: String) {
            self.app = app
            self.bundleID = bundleID
            self.title = title
        }
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let index: Int
        public let app: String
        public let bundleID: String
        public let label: String
        public let startsApp: Bool

        public var id: Int { index }
    }

    public struct Plan: Sendable, Equatable {
        public let quitting: [String]
        public let closing: [Int]
    }

    public static func rows(for windows: [Candidate]) -> [Row] {
        var result: [Row] = []
        for group in groups(in: windows) {
            let labels = labels(in: group)
            for (position, index) in group.indices.enumerated() {
                result.append(
                    Row(
                        index: index, app: group.app, bundleID: group.bundleID,
                        label: labels[position], startsApp: position == 0))
            }
        }
        return result
    }

    public static func plan(selected: Set<Int>, among windows: [Candidate]) -> Plan {
        var quitting: [String] = []
        var closing: [Int] = []

        for group in groups(in: windows) {
            let chosen = group.indices.filter { selected.contains($0) }
            guard !chosen.isEmpty else { continue }
            if chosen.count == group.indices.count, group.bundleID != finderBundleID {
                quitting.append(group.bundleID)
            } else {
                closing.append(contentsOf: chosen)
            }
        }
        return Plan(quitting: quitting, closing: closing.sorted())
    }

    private struct Group {
        let bundleID: String
        let app: String
        var indices: [Int]
        var titles: [String]
    }

    private static func groups(in windows: [Candidate]) -> [Group] {
        var result: [Group] = []
        var position: [String: Int] = [:]

        for (index, window) in windows.enumerated() {
            let title = WindowIdentity.stableTitle(window.title)
            if let at = position[window.bundleID] {
                result[at].indices.append(index)
                result[at].titles.append(title)
            } else {
                position[window.bundleID] = result.count
                result.append(
                    Group(
                        bundleID: window.bundleID, app: window.app,
                        indices: [index], titles: [title]))
            }
        }
        return result
    }

    private static func labels(in group: Group) -> [String] {
        guard group.titles.count > 1 else { return group.titles.map { _ in group.app } }

        var counts: [String: Int] = [:]
        for title in group.titles { counts[title, default: 0] += 1 }

        let isNamed = group.titles.map { !$0.isEmpty && counts[$0] == 1 }
        let unnamedCount = isNamed.filter { !$0 }.count

        var result: [String] = []
        var ordinal = 0
        for (position, title) in group.titles.enumerated() {
            if isNamed[position] {
                result.append("\(group.app) · \(shorten(title))")
            } else if unnamedCount > 1 {
                ordinal += 1
                result.append("\(group.app) \(ordinal)")
            } else {
                result.append(group.app)
            }
        }
        return result
    }

    private static func shorten(_ title: String) -> String {
        title.count > titleLimit ? String(title.prefix(titleLimit)) + "…" : title
    }
}
