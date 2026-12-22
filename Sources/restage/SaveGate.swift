import AppKit
import RestageKit
import SwiftUI

@MainActor
final class SaveGate {
    weak var button: NSButton? {
        didSet { button?.isEnabled = isOpen }
    }

    var isOpen: Bool {
        didSet { button?.isEnabled = isOpen }
    }

    init(isOpen: Bool) {
        self.isOpen = isOpen
    }
}

struct NothingSelectedNote: View {
    var body: some View {
        Text(L10n.string("draft.nothing_selected.body"))
            .font(.system(size: 11))
            .foregroundStyle(PanelPalette.warning)
    }
}
