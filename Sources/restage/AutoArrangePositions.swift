import Foundation
import RestageKit
import RestageKitDarwin

@MainActor
final class AutoArrangePositions {
    private(set) var beforeChange: PositionSnapshot?
    private var returns = ReturnPositions()
    private var idle: PositionSnapshot?
    private var changeBeganAt: Date?
    private var isChanging = false
    private var owner: String?

    static func snapshot() -> PositionSnapshot? {
        guard let displays = DisplayCatalog.current() else { return nil }
        return PositionSnapshot(screens: displays.screens, frames: VisibleWindowFrames.current())
    }

    static func versionEditedAt(
        in config: WorkspaceConfig, for configuration: DisplayConfiguration
    ) -> Date? {
        config.versions.first { $0.configuration == configuration }?.editedAt
    }

    func ownerChanged(to newOwner: String?) {
        guard newOwner != owner else { return }
        owner = newOwner
        returns.forgetAll()
    }

    func noteIdle() {
        idle = Self.snapshot()
    }

    func changeBegan(isRunning: Bool, isArranging: Bool) {
        guard !isChanging else { return }
        isChanging = true
        guard !isArranging else { return }
        changeBeganAt = Date()
        beforeChange = isRunning ? idle : Self.snapshot()
    }

    func settled(
        to configuration: DisplayConfiguration, hasBaseline: Bool, isArranging: Bool,
        ownerConfig: WorkspaceConfig?
    ) {
        isChanging = false
        guard hasBaseline, !isArranging, let snapshot = beforeChange, let leftAt = changeBeganAt,
              snapshot.configuration != configuration, let owner, let ownerConfig else { return }
        returns.leave(Departure(
            snapshot: snapshot, leftAt: leftAt, owner: owner,
            versionEditedAt: Self.versionEditedAt(in: ownerConfig, for: snapshot.configuration)))
    }

    func releaseBeforeChange() {
        beforeChange = nil
        changeBeganAt = nil
    }

    func departure(
        returningTo configuration: DisplayConfiguration, owner: String, config: WorkspaceConfig,
        at date: Date
    ) -> Departure? {
        returns.departure(
            returningTo: configuration, at: date, owner: owner,
            versionEditedAt: Self.versionEditedAt(in: config, for: configuration))
    }
}
