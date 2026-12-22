import Combine
import RestageKit

enum Placement: Hashable {
    case slot(Slot)
    case fullscreen
    case keepSize

    var label: String {
        switch self {
        case .slot(let slot): return SlotLabel.text(slot)
        case .fullscreen: return L10n.string("placement.fullscreen")
        case .keepSize: return L10n.string("placement.keep_size")
        }
    }
}

@MainActor
final class DraftEditor: ObservableObject {
    @Published var name: String
    @Published var excluded: Set<Int> = []
    @Published var placements: [Int: Placement] = [:]
    @Published var added: [ItemDraft] = []
    @Published var tabs: [Int: [String]] = [:]
    @Published var folders: [Int: String?] = [:]
    @Published var hideOthers: Bool

    private let draft: WorkspaceDraft
    private let total: Int

    init(draft: WorkspaceDraft) {
        self.name = draft.name
        self.draft = draft
        self.total = draft.itemCount
        self.hideOthers = draft.hideOthers
    }

    var keptCount: Int { total - excluded.count + added.count }

    var canSave: Bool { result.itemCount > 0 }

    func toggle(_ index: Int) {
        if excluded.contains(index) {
            excluded.remove(index)
        } else {
            excluded.insert(index)
        }
    }

    func setAll(kept: Bool) {
        excluded = kept ? [] : Set(0..<total)
    }

    func add(_ item: ItemDraft) {
        added.append(item)
    }

    func removeAdded(at offset: Int) {
        guard added.indices.contains(offset) else { return }
        added.remove(at: offset)
    }

    func addedTabs(at offset: Int) -> [String] {
        added.indices.contains(offset) ? added[offset].tabs : []
    }

    func setAddedTabs(_ urls: [String], at offset: Int) {
        guard added.indices.contains(offset) else { return }
        added[offset].kind = .browser(tabs: urls)
    }

    func setFolder(_ path: String?, at index: Int) {
        folders[index] = .some(path)
    }

    func setAddedFolder(_ path: String?, at offset: Int) {
        guard added.indices.contains(offset) else { return }
        added[offset].open = path
    }

    var result: WorkspaceDraft {
        var slots: [Int: Slot] = [:]
        var fullscreen: [Int: Bool] = [:]
        for (index, placement) in placements {
            switch placement {
            case .slot(let slot):
                slots[index] = slot
                fullscreen[index] = false
            case .fullscreen:
                fullscreen[index] = true
            case .keepSize:
                break
            }
        }
        var result = DraftSelection.apply(
            excluding: excluded, slots: slots, fullscreen: fullscreen, tabs: tabs,
            folders: folders, added: added, to: draft)
        result.hideOthers = hideOthers
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { result.name = WorkspaceName.normalize(trimmed) }
        return result
    }
}
