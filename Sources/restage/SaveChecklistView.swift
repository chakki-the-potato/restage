import RestageKit
import SwiftUI

@MainActor
final class SaveChecklistModel: ObservableObject {
    @Published var rows: [ChecklistRow]
    @Published var hideOthers: Bool
    @Published var isWaitingForDisplays = false
    @Published var didChangeConfiguration = false

    let captured: WorkspaceDraft

    init(captured: WorkspaceDraft, rows: [ChecklistRow]) {
        self.captured = captured
        self.rows = rows
        self.hideOthers = captured.hideOthers
    }

    var result: WorkspaceDraft {
        var draft = SaveChecklist.draft(from: rows, of: captured)
        draft.hideOthers = hideOthers
        return draft
    }

    var hasSelection: Bool { result.itemCount > 0 }

    var canSave: Bool { hasSelection && !isWaitingForDisplays }

    func setChecked(_ checked: Bool, row: Int) {
        rows[row].setChecked(checked)
    }

    func setChecked(_ checked: Bool, tab: Int, of row: Int) {
        rows[row].tabs[tab].isChecked = checked
    }

    func setAll(_ checked: Bool) {
        for index in rows.indices { rows[index].setChecked(checked) }
    }
}

struct SaveChecklistView: View {
    @ObservedObject var model: SaveChecklistModel
    var onCanSaveChange: (Bool) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.isWaitingForDisplays {
                Label(L10n.string("checklist.waiting"), systemImage: "display.trianglebadge.exclamationmark")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(model.rows.indices, id: \.self) { index in
                        if startsScreen(index) { screenHeader(model.rows[index].screen) }
                        row(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !model.hasSelection { NothingSelectedNote() }
            HStack {
                Button(L10n.string("draft.select_all")) { model.setAll(true) }
                Button(L10n.string("draft.select_none")) { model.setAll(false) }
                Spacer()
                Toggle(L10n.string("draft.hide_others"), isOn: $model.hideOthers)
                    .toggleStyle(.checkbox)
            }
            .font(.system(size: 11))
        }
        .padding(4)
        .onChange(of: model.canSave) { onCanSaveChange($0) }
    }

    private func startsScreen(_ index: Int) -> Bool {
        index == 0 || model.rows[index - 1].screen != model.rows[index].screen
    }

    private func screenHeader(_ screen: Int) -> some View {
        let names: [ScreenName] = model.captured.screenNames
        let text: String = names.indices.contains(screen) ? ScreenLabel.text(names[screen]) : ""
        return Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }

    private func row(_ index: Int) -> some View {
        let entry: ChecklistRow = model.rows[index]
        return VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: Binding(
                get: { model.rows[index].isChecked },
                set: { model.setChecked($0, row: index) })
            ) {
                HStack(spacing: 6) {
                    Text(DraftSelection.label(app: entry.item.app, title: entry.item.titleHint))
                        .font(.system(size: 12))
                        .lineLimit(1)
                    ForEach(marks(entry), id: \.self) { mark in
                        Text(mark)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.07)))
                    }
                }
            }
            .toggleStyle(.checkbox)
            ForEach(entry.tabs.indices, id: \.self) { tab in
                Toggle(isOn: Binding(
                    get: { model.rows[index].tabs[tab].isChecked },
                    set: { model.setChecked($0, tab: tab, of: index) })
                ) {
                    HStack(spacing: 6) {
                        Text(entry.tabs[tab].url)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if entry.tabs[tab].isClosed {
                            Text(L10n.string("checklist.mark.closed"))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .toggleStyle(.checkbox)
                .disabled(!entry.isChecked)
                .padding(.leading, 20)
            }
        }
    }

    private func marks(_ entry: ChecklistRow) -> [String] {
        var result: [String] = []
        switch entry.state {
        case .open: break
        case .minimized: result.append(L10n.string("checklist.mark.minimized"))
        case .hidden: result.append(L10n.string("checklist.mark.hidden"))
        case .closed: result.append(L10n.string("checklist.mark.closed"))
        }
        if entry.item.fullscreen { result.append(L10n.string("placement.fullscreen")) }
        if !entry.item.wasOnCurrentSpace { result.append(L10n.string("draft.other_desktop")) }
        return result
    }
}
