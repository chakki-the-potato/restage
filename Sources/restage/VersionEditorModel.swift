import CoreGraphics
import RestageKit
import SwiftUI

@MainActor
final class VersionEditorModel: ObservableObject {
    @Published private(set) var screens: [ScreenDraft]
    @Published var snapsToCells = false

    let original: [ScreenDraft]
    let isEditable: Bool

    init(screens: [ScreenDraft], isEditable: Bool) {
        self.screens = screens
        self.original = screens
        self.isEditable = isEditable
    }

    var hasChanges: Bool { screens != original }

    var screenNames: [ScreenName] { ScreenName.names(for: screens.map(\.kind)) }

    func move(
        item index: Int, of screen: Int, to target: Int, origin: CGPoint, pointer: CGPoint
    ) {
        guard isEditable, screens.indices.contains(screen), screens.indices.contains(target),
              screens[screen].items.indices.contains(index) else { return }
        let item: ItemDraft = screens[screen].items[index]
        let placed: ItemDraft = snapsToCells
            ? EditorPlacement.snapped(item, at: pointer)
            : EditorPlacement.moved(item, to: origin)
        guard target != screen || placed != item else { return }
        var updated: [ScreenDraft] = screens
        updated[screen].items.remove(at: index)
        if target == screen {
            updated[target].items.insert(placed, at: index)
        } else {
            updated[target].items.append(placed)
        }
        screens = updated
    }

    func remove(item index: Int, of screen: Int) {
        guard isEditable, screens.indices.contains(screen),
              screens[screen].items.indices.contains(index) else { return }
        var updated: [ScreenDraft] = screens
        updated[screen].items.remove(at: index)
        screens = updated
    }
}
