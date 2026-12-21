import CoreGraphics
import Foundation
import RestageKit

@MainActor
struct FullScreenSequencer {
    struct Wanted {
        let pid: Int32
        let title: String?

        init(_ item: PlannedItem, pid: Int32) {
            self.pid = pid
            switch item {
            case .place(let placement): title = placement.selector.titleContains
            case .tabs: title = nil
            }
        }
    }

    static let spaceSwitchTimeout: Duration = .seconds(3)

    private let home: HomeSpace

    init(home: HomeSpace) {
        self.home = home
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
                .filter { !taken.contains($0.number) && map.isFullScreen($0.spaces) }
                .min { map.position(of: $0.spaces) < map.position(of: $1.spaces) }
            if let match { taken.insert(match.number) }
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
                element(number: match.number, pid: pid)
            }
            guard let window else { continue }
            await FullScreenController.exit(window)
            return
        }
    }

    private func element(number: Int, pid: Int32) -> AXWindow? {
        let windows: [AXWindow] = (try? AXWindow.windows(ofPID: pid)) ?? []
        return windows.first { $0.windowNumber == number }
    }
}
