import CoreGraphics
import Foundation
import RestageKit

@MainActor
struct FullScreenSequencer {
    struct Wanted {
        let pid: Int32
        let title: String?
        let tabs: TabPlan?

        init(_ item: PlannedItem, pid: Int32) {
            self.pid = pid
            switch item {
            case .place(let placement):
                title = placement.selector.titleContains
                tabs = nil
            case .tabs(let plan):
                title = nil
                tabs = plan.tabs.isEmpty ? nil : plan
            }
        }
    }

    static let spaceSwitchTimeout: Duration = .seconds(3)

    private let home: HomeSpace
    private let store: RestageStateStore

    init(home: HomeSpace, store: RestageStateStore) {
        self.home = home
        self.store = store
    }

    func returnHome() async {
        guard !home.isShown else { return }
        home.restore()
        _ = await Polling.poll(timeout: Self.spaceSwitchTimeout) { home.isShown ? true : nil }
    }

    func reorder(_ wanted: [Wanted]) async {
        guard wanted.count > 1, let map = SpaceInventory.map() else { return }
        var taken: Set<Int> = []
        let found: [TitledWindowLocator.Match?] = wanted.map { item in
            let match: TitledWindowLocator.Match? = candidates(item)
                .filter {
                    map.isFullScreen($0.spaces) && !taken.contains(map.position(of: $0.spaces))
                }
                .min { map.position(of: $0.spaces) < map.position(of: $1.spaces) }
            if let match { taken.insert(map.position(of: match.spaces)) }
            return match
        }
        let leaving: [Int] = FullScreenOrder.leaving(
            found.map { match in match.map { map.position(of: $0.spaces) } })
        guard !leaving.isEmpty else { return }
        for index in leaving {
            guard let match = found[index] else { continue }
            await leave(match, pid: wanted[index].pid)
        }
        await returnHome()
    }

    private func candidates(_ item: Wanted) -> [TitledWindowLocator.Match] {
        if let title = item.title {
            return TitledWindowLocator.matches(pid: item.pid, titleContains: title)
        }
        if let tabs = item.tabs,
           let held = BrowserWindowLocator.windows(holding: tabs, pid: item.pid, store: store) {
            return held
        }
        return CurrentState.entries(pid: item.pid).map { entry in
            TitledWindowLocator.Match(
                number: entry.number, frame: entry.frame,
                spaces: SpaceInventory.spaces(ofWindow: entry.number) ?? [])
        }
    }

    private func leave(_ match: TitledWindowLocator.Match, pid: Int32) async {
        for space in match.spaces {
            guard let display = SpaceInventory.display(of: space),
                  SpaceInventory.show(space: space, on: display) else { continue }
            let window: AXWindow? = await Polling.poll(timeout: Self.spaceSwitchTimeout) {
                element(on: space, pid: pid)
            }
            guard let window else { continue }
            await FullScreenController.exit(window)
            return
        }
    }

    private func element(on space: Int, pid: Int32) -> AXWindow? {
        let windows: [AXWindow] = (try? AXWindow.windows(ofPID: pid)) ?? []
        return windows.first { window in
            guard window.isFullScreen, let number = window.windowNumber else { return false }
            return SpaceInventory.spaces(ofWindow: number)?.contains(space) == true
        }
    }
}
