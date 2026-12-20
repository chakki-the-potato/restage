import CoreGraphics
import Foundation
import RestageKit

@MainActor
public final class DisplayChangeMonitor {
    private static var active: [ObjectIdentifier: DisplayChangeMonitor] = [:]
    private static var isRegistered = false

    private let onBegin: (@MainActor () -> Void)?
    private let onChange: @MainActor () -> Void
    private let onSettle: @MainActor () -> Void
    private var stability = DisplayStability()

    public init(
        onBegin: (@MainActor () -> Void)? = nil,
        onChange: @escaping @MainActor () -> Void, onSettle: @escaping @MainActor () -> Void
    ) {
        self.onBegin = onBegin
        self.onChange = onChange
        self.onSettle = onSettle
    }

    public func start() {
        Self.registerIfNeeded()
        Self.active[ObjectIdentifier(self)] = self
    }

    public func stop() {
        Self.active[ObjectIdentifier(self)] = nil
        stability = DisplayStability()
    }

    public func restart() {
        stability.noteChange(at: Date())
        scheduleSettle()
    }

    private func noteChange() {
        onChange()
        restart()
    }

    private func scheduleSettle() {
        guard let settlesAt = stability.settlesAt else { return }
        let delay: TimeInterval = max(0, settlesAt.timeIntervalSinceNow)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, Self.active[ObjectIdentifier(self)] != nil,
                      self.stability.isWaiting else { return }
                guard !ScreenLock.isLocked() else {
                    self.restart()
                    return
                }
                guard self.stability.settle(at: Date()) else {
                    self.scheduleSettle()
                    return
                }
                self.onSettle()
            }
        }
    }

    private static func registerIfNeeded() {
        guard !isRegistered else { return }
        isRegistered = true
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            guard flags != .beginConfigurationFlag else {
                guard Thread.isMainThread else {
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { DisplayChangeMonitor.broadcastBegin() }
                    }
                    return
                }
                MainActor.assumeIsolated { DisplayChangeMonitor.broadcastBegin() }
                return
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    DisplayChangeMonitor.broadcast()
                }
            }
        }, nil)
    }

    private static func broadcastBegin() {
        for monitor in active.values {
            monitor.onBegin?()
        }
    }

    private static func broadcast() {
        for monitor in active.values {
            monitor.noteChange()
        }
    }
}
