import RestageKit

extension ScreenPlan {
    func wantsFullScreen(_ placement: Placement) -> Bool {
        placement.fullscreen || mode == .fullscreen
    }

    func wantsFullScreen(_ plan: TabPlan) -> Bool {
        plan.fullscreen || mode == .fullscreen
    }

    func wantsFullScreen(_ item: PlannedItem) -> Bool {
        switch item {
        case .place(let placement): return wantsFullScreen(placement)
        case .tabs(let plan): return wantsFullScreen(plan)
        }
    }
}
