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
            let labels = labels(for: group, among: windows)
            for (position, index) in group.indices.enumerated() {
                result.append(
                    Row(
                        index: index, app: windows[index].app, bundleID: group.bundleID,
                        label: labels[index] ?? windows[index].app,
                        startsApp: position == 0))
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
        let indices: [Int]
    }

    private static func groups(in windows: [Candidate]) -> [Group] {
        var order: [String] = []
        var indices: [String: [Int]] = [:]
        for (index, window) in windows.enumerated() {
            if indices[window.bundleID] == nil { order.append(window.bundleID) }
            indices[window.bundleID, default: []].append(index)
        }
        return order.map { Group(bundleID: $0, indices: indices[$0] ?? []) }
    }

    private static func labels(for group: Group, among windows: [Candidate]) -> [Int: String] {
        guard let first = group.indices.first else { return [:] }
        let app = windows[first].app
        guard group.indices.count > 1 else { return [first: app] }

        var counts: [String: Int] = [:]
        for index in group.indices {
            counts[WindowIdentity.stableTitle(windows[index].title), default: 0] += 1
        }

        var result: [Int: String] = [:]
        var unnamed: [Int] = []
        for index in group.indices {
            let title = WindowIdentity.stableTitle(windows[index].title)
            if !title.isEmpty, counts[title] == 1 {
                result[index] = "\(app) · \(shorten(title))"
            } else {
                unnamed.append(index)
            }
        }

        guard unnamed.count > 1 else {
            for index in unnamed { result[index] = app }
            return result
        }
        for (ordinal, index) in unnamed.enumerated() { result[index] = "\(app) \(ordinal + 1)" }
        return result
    }

    private static func shorten(_ title: String) -> String {
        title.count > titleLimit ? String(title.prefix(titleLimit)) + "…" : title
    }
}
