import AppKit
import RestageKit
import SwiftUI

@MainActor
final class CloseWindowsModel: ObservableObject {
    @Published var selected: Set<Int>

    let rows: [CloseSelection.Row]

    init(rows: [CloseSelection.Row]) {
        self.rows = rows
        self.selected = Set(rows.map(\.index))
    }

    var everything: Set<Int> { Set(rows.map(\.index)) }

    func toggle(_ index: Int) {
        if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
    }

    func setAll(_ chosen: Bool) {
        selected = chosen ? everything : []
    }
}

struct CloseWindowsView: View {
    @ObservedObject var model: CloseWindowsModel
    let details: [Int: String]

    static let width: CGFloat = 420
    static let height: CGFloat = 320

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.rows) { row in line(row) }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: Self.width, height: Self.height)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(L10n.string("close.selected", model.selected.count))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Button(L10n.string("close.select_all")) { model.setAll(true) }
                .buttonStyle(.link)
                .font(.system(size: 11))
            Button(L10n.string("close.select_none")) { model.setAll(false) }
                .buttonStyle(.link)
                .font(.system(size: 11))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func line(_ row: CloseSelection.Row) -> some View {
        let isChosen = model.selected.contains(row.index)
        return HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { isChosen },
                set: { _ in model.toggle(row.index) }))
                .toggleStyle(.checkbox)
                .labelsHidden()

            icon(row)

            Text(row.label)
                .font(.system(size: 12))
                .lineLimit(1)

            if let detail = details[row.index] {
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)
        }
        .opacity(isChosen ? 1 : 0.45)
        .padding(.horizontal, 10)
        .padding(.top, row.startsApp ? 6 : 2)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func icon(_ row: CloseSelection.Row) -> some View {
        switch WorkspaceIcons.mark(bundleID: row.bundleID, name: row.app) {
        case .icon(let image):
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
        case .monogram(let letter), .missing(let letter):
            Text(letter)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
        }
    }
}
