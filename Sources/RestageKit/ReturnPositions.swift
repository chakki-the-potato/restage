import CoreGraphics
import Foundation

public struct PositionSnapshot: Sendable {
    private struct Spot: Sendable {
        let screen: Int
        let ratio: RatioFrame
    }

    public let configuration: DisplayConfiguration
    private let screens: [ActiveScreen]
    private let spots: [Int: Spot]

    public init(screens: [ActiveScreen], frames: [Int: CGRect]) {
        let screenFrames: [CGRect] = screens.map(\.frame)
        configuration = DisplayConfiguration(kinds: screens.map(\.kind))
        self.screens = screens
        spots = frames.reduce(into: [:]) { result, entry in
            guard let index = WindowGeometry.screenIndex(containing: entry.value, in: screenFrames)
            else { return }
            result[entry.key] = Spot(
                screen: index,
                ratio: WindowGeometry.ratio(of: entry.value, in: screens[index].display))
        }
    }

    public func targets(on current: [ActiveScreen]) -> [Int: CGRect] {
        let pairs: [ScreenPair] = ScreenMatcher.pairs(saved: screens, current: current)
        return spots.reduce(into: [:]) { result, entry in
            guard let pair = pairs.first(where: { $0.saved == entry.value.screen }),
                  let target = WindowGeometry.target(
                    slot: nil, frame: entry.value.ratio, in: current[pair.current].display)
            else { return }
            result[entry.key] = target
        }
    }
}

public struct Departure: Sendable {
    public let snapshot: PositionSnapshot
    public let leftAt: Date
    public let owner: String
    public let versionEditedAt: Date?

    public init(snapshot: PositionSnapshot, leftAt: Date, owner: String, versionEditedAt: Date?) {
        self.snapshot = snapshot
        self.leftAt = leftAt
        self.owner = owner
        self.versionEditedAt = versionEditedAt
    }
}

public struct ReturnPositions: Sendable {
    public static let returnInterval: TimeInterval = 12 * 60 * 60

    private var departures: [DisplayConfiguration: Departure] = [:]

    public init() {}

    public mutating func leave(_ departure: Departure) {
        departures[departure.snapshot.configuration] = departure
    }

    public mutating func forgetAll() {
        departures = [:]
    }

    public func departure(
        returningTo configuration: DisplayConfiguration, at date: Date, owner: String,
        versionEditedAt: Date?
    ) -> Departure? {
        guard let departure = departures[configuration], departure.owner == owner,
              departure.versionEditedAt == versionEditedAt,
              date.timeIntervalSince(departure.leftAt) <= Self.returnInterval else { return nil }
        return departure
    }
}
