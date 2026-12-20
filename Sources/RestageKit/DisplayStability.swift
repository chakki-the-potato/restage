import Foundation

public struct DisplayStability: Sendable, Equatable {
    public static let quietInterval: TimeInterval = 5

    public private(set) var lastChange: Date?

    public init(lastChange: Date? = nil) {
        self.lastChange = lastChange
    }

    public var settlesAt: Date? {
        lastChange.map { $0.addingTimeInterval(Self.quietInterval) }
    }

    public var isWaiting: Bool { lastChange != nil }

    public mutating func noteChange(at date: Date) {
        lastChange = date
    }

    public func isStable(at date: Date) -> Bool {
        guard let settlesAt else { return true }
        return date >= settlesAt
    }

    public mutating func settle(at date: Date) -> Bool {
        guard let settlesAt, date >= settlesAt else { return false }
        lastChange = nil
        return true
    }
}
