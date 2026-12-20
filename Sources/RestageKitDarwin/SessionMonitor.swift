import AppKit

public enum SessionEvent: Equatable, Sendable {
    case screenLocked
    case screenUnlocked
    case screenSaverStarted
    case screenSaverStopped
    case displaysSlept
    case displaysWoke
    case systemWillSleep
    case systemDidWake

    public var stopsRun: Bool {
        switch self {
        case .screenLocked, .displaysSlept, .systemWillSleep: return true
        case .screenUnlocked, .screenSaverStarted, .screenSaverStopped, .displaysWoke,
             .systemDidWake:
            return false
        }
    }
}

@MainActor
public final class SessionMonitor {
    private let onEvent: @MainActor (SessionEvent) -> Void
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    public init(onEvent: @escaping @MainActor (SessionEvent) -> Void) {
        self.onEvent = onEvent
    }

    public func start() {
        guard observers.isEmpty else { return }
        let workspace: NotificationCenter = NSWorkspace.shared.notificationCenter
        let distributed: NotificationCenter = DistributedNotificationCenter.default()
        observe(distributed, "com.apple.screenIsLocked", .screenLocked)
        observe(distributed, "com.apple.screenIsUnlocked", .screenUnlocked)
        observe(distributed, "com.apple.screensaver.didstart", .screenSaverStarted)
        observe(distributed, "com.apple.screensaver.didstop", .screenSaverStopped)
        observe(workspace, NSWorkspace.screensDidSleepNotification, .displaysSlept)
        observe(workspace, NSWorkspace.screensDidWakeNotification, .displaysWoke)
        observe(workspace, NSWorkspace.willSleepNotification, .systemWillSleep)
        observe(workspace, NSWorkspace.didWakeNotification, .systemDidWake)
    }

    public func stop() {
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        observers = []
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ event: SessionEvent) {
        observe(center, Notification.Name(name), event)
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ event: SessionEvent
    ) {
        let token: NSObjectProtocol = center.addObserver(
            forName: name, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.onEvent(event)
            }
        }
        observers.append((center: center, token: token))
    }
}
