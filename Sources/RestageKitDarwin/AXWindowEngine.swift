import CoreGraphics
import RestageKit

@MainActor
public struct AXWindowEngine: WindowEngine {
    static let staleRetryTimeout: Duration = .seconds(10)

    private let claims = WindowClaims()

    public init() {}

    public func launch(_ app: AppID) async throws -> ProcessHandle {
        guard AccessibilityPermission.isTrusted() else {
            throw EngineError.accessibilityNotTrusted
        }
        let bundleID = try InstalledApps.bundleID(for: app)
        return try await AppLauncher.launch(bundleID: bundleID)
    }

    public func waitForWindow(
        _ handle: ProcessHandle, selector: WindowSelector, timeout: Duration,
        mayFollowOtherSpaces: Bool = false, claim: Bool = true
    ) async throws -> WindowHandle {
        try await waitForWindow(
            handle, selector: selector, timeout: timeout,
            mayFollowOtherSpaces: mayFollowOtherSpaces, claim: claim, preferring: nil)
    }

    public func waitForWindow(
        _ handle: ProcessHandle, selector: WindowSelector, timeout: Duration,
        mayFollowOtherSpaces: Bool = false, claim: Bool = true, preferring remembered: Int?
    ) async throws -> WindowHandle {
        try await WindowWaiter.wait(
            pid: handle.pid, timeout: timeout, selector: selector,
            mayFollowOtherSpaces: mayFollowOtherSpaces, claims: claim ? claims : nil,
            preferring: remembered)
    }

    public func claim(pid: Int32, matching target: CGRect) {
        guard let windows = try? AXWindow.windows(ofPID: pid) else { return }
        guard let window = windows.first(where: { window in
            guard let frame = window.currentFrame else { return false }
            return CurrentState.matches(frame, target)
        }) else { return }
        claims.claim(window)
    }

    func claim(_ window: AXWindow) {
        claims.claim(window)
    }

    public func place(
        _ window: WindowHandle, target: CGRect, display: DisplayInfo
    ) async -> PlacementResult {
        guard let axWindow = window as? AXWindow else {
            return .failed(expected: .zero, actual: nil, reason: L10n.string("error.window.unsupported_handle"))
        }
        let result = await placeOnce(axWindow, target: target, bounds: display.axBounds)

        guard case .failed = result, axWindow.isStale else { return result }
        guard let fresh = try? await WindowWaiter.wait(
            pid: axWindow.pid, timeout: Self.staleRetryTimeout, claims: claims)
        else { return result }
        return await placeOnce(fresh, target: target, bounds: display.axBounds)
    }

    private func placeOnce(
        _ window: AXWindow, target: CGRect, bounds: CGRect
    ) async -> PlacementResult {
        await WindowWaiter.prepareForDesktopPlacement(window)
        return await WindowPlacer.keepInside(
            window, after: WindowPlacer.place(window, target: target), bounds: bounds)
    }

    public func fullscreen(_ window: WindowHandle) async -> PlacementResult {
        guard let axWindow = window as? AXWindow else {
            return .failed(expected: .zero, actual: nil, reason: L10n.string("error.window.unsupported_handle"))
        }
        return await FullScreenController.enter(axWindow)
    }

    public func exitFullscreen(_ window: WindowHandle) async -> Bool {
        guard let axWindow = window as? AXWindow else { return false }
        return await FullScreenController.exit(axWindow)
    }
}
