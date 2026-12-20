import Foundation

public struct AutoArrangeEntry: Sendable, Equatable {
    public let name: String
    public let isOn: Bool
    public let createdAt: Date?

    public init(name: String, isOn: Bool, createdAt: Date?) {
        self.name = name
        self.isOn = isOn
        self.createdAt = createdAt
    }
}

public enum AutoArrangeOwnership {
    public static func owner(among entries: [AutoArrangeEntry]) -> String? {
        entries.first(where: \.isOn)?.name
    }

    public static func handOver(deleting name: String, among entries: [AutoArrangeEntry]) -> String? {
        guard entries.contains(where: { $0.name == name && $0.isOn }) else { return nil }
        return entries
            .filter { $0.name != name }
            .min { lhs, rhs in
                switch (lhs.createdAt, rhs.createdAt) {
                case (let left?, let right?) where left != right: return left < right
                case (.some, nil): return true
                case (nil, .some): return false
                default: return lhs.name < rhs.name
                }
            }?
            .name
    }
}
