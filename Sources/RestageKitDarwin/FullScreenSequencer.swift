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
    static let holdTime: Duration = .seconds(1)
    static let returnRounds = 3

    private let home: HomeSpace
    private let store: RestageStateStore

    init(home: HomeSpace, store: RestageStateStore) {
        self.home = home
        self.store = store
    }

    func returnHome() async {
        var rounds: Int = 0
        while !home.isShown, rounds < Self.returnRounds, !Task.isCancelled {
            rounds += 1
            home.restore()
            _ = await Polling.poll(timeout: Self.spaceSwitchTimeout) { home.isShown ? true : nil }
            _ = await Polling.poll(timeout: Self.holdTime) { home.isShown ? nil : true }
        }
    }

    func approach(_ item: Wanted) async {
        await returnHome()
        guard let map = SpaceInventory.map() else { return }
        let held: [TitledWindowLocator.Match] = identified(item) ?? []
        guard !held.isEmpty,
              !held.contains(where: { map.isCurrent($0.spaces) || map.isFullScreen($0.spaces) }),
              let space = held.first?.spaces.first,
              let display = SpaceInventory.display(of: space) else { return }
        SpaceInventory.show(space: space, on: display)
        _ = await Polling.poll(timeout: Self.spaceSwitchTimeout) {
            SpaceInventory.currentSpaceIDs()?.contains(space) == true ? true : nil
        }
    }

    func reorder(_ wanted: [Wanted]) async {
        guard wanted.count > 1, let map = SpaceInventory.map() else { return }
        var taken: Set<Int> = []
        var takenWindows: Set<Int> = []
        let found: [TitledWindowLocator.Match?] = wanted.map { item in
            let match: TitledWindowLocator.Match? = candidates(item)
                .filter { candidate in
                    guard map.isFullScreen(candidate.spaces),
                          !takenWindows.contains(candidate.number) else { return false }
                    return map.isSharedFullScreen(candidate.spaces)
                        || !taken.contains(map.position(of: candidate.spaces))
                }
                .min { map.position(of: $0.spaces) < map.position(of: $1.spaces) }
            if let match {
                taken.insert(map.position(of: match.spaces))
                takenWindows.insert(match.number)
            }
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

    private func identified(_ item: Wanted) -> [TitledWindowLocator.Match]? {
        if let title = item.title {
            return TitledWindowLocator.matches(pid: item.pid, titleContains: title)
        }
        guard let tabs = item.tabs else { return nil }
        return BrowserWindowLocator.windows(holding: tabs, pid: item.pid, store: store)
    }

    private func candidates(_ item: Wanted) -> [TitledWindowLocator.Match] {
        if let held = identified(item) { return held }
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
                element(number: match.number, on: space, pid: pid)
            }
            guard let window else { continue }
            await FullScreenController.exit(window)
            return
        }
    }

    private func element(number: Int, on space: Int, pid: Int32) -> AXWindow? {
        let here: [AXWindow] = ((try? AXWindow.windows(ofPID: pid)) ?? []).filter { window in
            guard window.isFullScreen, let own = window.windowNumber else { return false }
            return SpaceInventory.spaces(ofWindow: own)?.contains(space) == true
        }
        return here.first { $0.windowNumber == number } ?? here.first
    }
}
