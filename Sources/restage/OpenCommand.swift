import Foundation
import RestageKit
import RestageKitDarwin

@MainActor
enum OpenCommand {
    static func run(target: String) async -> Int32 {
        switch RunPreparation.prepare(target) {
        case .blocked(let reason):
            print(reason)
            return 1
        case .unreadable(let reason):
            print(reason)
            return 2
        case .locked:
            print(RunPreparation.lockedMessage)
            return 1
        case .noVersion:
            print(RunPreparation.noVersionMessage)
            return 1
        case .ready(let config, let resolved):
            CycleSettings.lastOpened = target
            AutoArrangeController.record(resolved.workspace, .run)
            let outcomes = await WorkspaceRunner().run(resolved)
            let hidden = await HideOthers.run(config, resolved)

            print(RunReport.render(
                workspace: resolved.workspace, outcomes: outcomes, hidden: hidden))
            return RunReport.hasFailure(outcomes) ? 1 : 0
        }
    }
}
