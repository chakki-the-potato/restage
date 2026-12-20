import RestageKit
import RestageKitDarwin

@MainActor
enum WorkspaceLauncher {
    enum Outcome {
        case succeeded
        case partial(String)
        case failed(String)

        var message: String? {
            switch self {
            case .succeeded: return nil
            case .partial(let text), .failed(let text): return text
            }
        }
    }

    static func run(
        _ name: String, onProgress: ((RunProgress) -> Void)? = nil
    ) async -> Outcome {
        switch RunPreparation.prepare(name) {
        case .blocked(let reason), .unreadable(let reason):
            return .failed(reason)
        case .noVersion:
            return .failed(RunPreparation.noVersionMessage)
        case .ready(let config, let resolved):
            let outcomes = await WorkspaceRunner().run(resolved, onProgress: onProgress)
            let hidden = await HideOthers.run(config, resolved)
            guard let summary = RunFailures.summary(outcomes) else { return .succeeded }
            guard let note = HideOthers.note(hidden) else { return .partial(summary) }
            return .partial(summary + "\n" + note)
        }
    }
}
