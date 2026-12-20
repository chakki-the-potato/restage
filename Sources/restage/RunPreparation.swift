import RestageKit
import RestageKitDarwin

@MainActor
enum RunPreparation {
    enum Outcome {
        case ready(config: WorkspaceConfig, resolved: ResolvedWorkspace)
        case blocked(String)
        case unreadable(String)
        case locked
        case noVersion
    }

    static var noVersionMessage: String {
        L10n.string("run.no_version.title") + "\n" + L10n.string("run.no_version.body")
    }

    static var lockedMessage: String { L10n.string("run.locked") }

    static func prepare(_ target: String) -> Outcome {
        guard AccessibilityPermission.isTrusted() else {
            return .blocked(AccessibilityPermission.onboardingMessage)
        }
        guard !ScreenLock.isLocked() else {
            return .locked
        }
        guard let displays = DisplayCatalog.current() else {
            return .blocked(L10n.string("error.display.unavailable"))
        }

        let config: WorkspaceConfig
        do {
            let path = try WorkspaceRegistry().resolve(target)
            config = try ConfigLoader.load(path: path)
        } catch {
            return .unreadable("\(error)")
        }

        guard let picked = VersionPicker.pick(from: config, for: displays.configuration) else {
            return .noVersion
        }
        let resolved = WorkspaceResolver.resolve(
            picked.version, workspace: config.workspace, displays: displays)
        return .ready(config: config, resolved: resolved)
    }
}
