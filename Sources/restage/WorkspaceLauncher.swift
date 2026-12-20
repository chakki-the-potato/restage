import RestageKit
import RestageKitDarwin

@MainActor
enum WorkspaceLauncher {
    struct Result {
        let results: [RunResult]
        let note: String?
    }

    static func execute(
        _ config: WorkspaceConfig, _ resolved: ResolvedWorkspace,
        onProgress: ((RunProgress) -> Void)? = nil
    ) async -> Result? {
        let outcomes: [ItemOutcome] = await WorkspaceRunner().run(resolved, onProgress: onProgress)
        guard !Task.isCancelled else { return nil }
        let results: [RunResult] = outcomes.map(OtherSpaceVerdict.result(for:))
        let hidden: [String] = await HideOthers.run(config, resolved)
        guard !Task.isCancelled else { return nil }
        return Result(results: results, note: HideOthers.note(hidden))
    }
}
