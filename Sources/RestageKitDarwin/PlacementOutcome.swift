import RestageKit

extension ItemOutcome {
    init(from result: PlacementResult, placement: Placement, screen: ScreenPlan) {
        switch result {
        case .ok(let actual, _, _, let warnings):
            self.init(
                screenID: screen.id, app: placement.app, status: .placed,
                expected: placement.target, actual: actual,
                detail: warnings.joined(separator: "; "))
        case .constrained(let actual, let expected, let reason):
            self.init(
                screenID: screen.id, app: placement.app, status: .constrained,
                expected: expected, actual: actual, detail: reason)
        case .failed(let expected, let actual, let reason):
            self.init(
                screenID: screen.id, app: placement.app, status: .failed,
                expected: expected, actual: actual, detail: reason)
        }
    }
}
