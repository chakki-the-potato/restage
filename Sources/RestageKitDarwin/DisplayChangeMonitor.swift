import CoreGraphics
import Foundation

@MainActor
public final class DisplayChangeMonitor {
    public static let quietInterval: TimeInterval = 5

    private static var active: [ObjectIdentifier: DisplayChangeMonitor] = [:]
    private static var isRegistered = false

    private let onChange: @MainActor () -> Void
    private let onSettle: @MainActor () -> Void
    private var generation = 0

    public init(
        onChange: @escaping @MainActor () -> Void, onSettle: @escaping @MainActor () -> Void
    ) {
        self.onChange = onChange
        self.onSettle = onSettle
    }

    public func start() {
        Self.registerIfNeeded()
        Self.active[ObjectIdentifier(self)] = self
    }

    public func stop() {
        Self.active[ObjectIdentifier(self)] = nil
        generation += 1
    }

    private func noteChange() {
        onChange()
        scheduleSettle()
    }

    private func scheduleSettle() {
        generation += 1
        let expected: Int = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.quietInterval) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == expected,
                      Self.active[ObjectIdentifier(self)] != nil else { return }
                guard !ScreenLock.isLocked() else {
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
            guard flags != .beginConfigurationFlag else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    DisplayChangeMonitor.broadcast()
                }
            }
        }, nil)
    }

    private static func broadcast() {
        for monitor in active.values {
            monitor.noteChange()
        }
    }
}
