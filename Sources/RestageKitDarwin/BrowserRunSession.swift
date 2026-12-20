import RestageKit

struct BrowserGroupMember {
    fileprivate let key: BrowserRunSession.GroupKey
    let index: Int
    let group: [TabPlan]
}

@MainActor
final class BrowserRunSession {
    fileprivate struct GroupKey: Hashable {
        let app: String
        let profile: String?
    }

    private struct Member {
        let screenID: String
        let plan: TabPlan

        var key: GroupKey { GroupKey(app: plan.app.rawValue.lowercased(), profile: plan.profile) }
    }

    private let members: [Member]
    private var decided: [GroupKey: [Int: Int]] = [:]

    init(resolved: ResolvedWorkspace) {
        members = resolved.screens.flatMap { screen in
            screen.items.compactMap { item -> Member? in
                guard case .tabs(let plan) = item, !plan.tabs.isEmpty else { return nil }
                return Member(screenID: screen.id, plan: plan)
            }
        }
    }

    func member(for plan: TabPlan, screenID: String) -> BrowserGroupMember? {
        guard let found = members.first(where: { $0.screenID == screenID && $0.plan == plan })
        else { return nil }
        let peers: [Member] = members.filter { $0.key == found.key }
        guard let index = peers.firstIndex(where: { $0.screenID == screenID && $0.plan == plan })
        else { return nil }
        return BrowserGroupMember(key: found.key, index: index, group: peers.map(\.plan))
    }

    func decidedWindows(of member: BrowserGroupMember) -> [Int: Int] {
        decided[member.key] ?? [:]
    }

    func decide(_ member: BrowserGroupMember, peer: Int, windowID: Int) {
        guard decided[member.key]?[peer] == nil else { return }
        decided[member.key, default: [:]][peer] = windowID
    }
}
