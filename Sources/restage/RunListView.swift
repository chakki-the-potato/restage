import RestageKit
import SwiftUI

struct RunListView: View {
    let list: RunList
    let isBusy: Bool
    let onRetry: () -> Void
    let onAccept: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(list.rows) { row in
                rowView(row)
            }
            if let note = list.note {
                Text(note)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            footer
        }
        .padding(.horizontal, 11)
        .padding(.bottom, 9)
    }

    private func rowView(_ row: RunRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol(for: row.mark))
                .font(.system(size: 10))
                .foregroundStyle(color(for: row.mark))
                .frame(width: 12)
            Text(row.label)
                .font(.system(size: 11))
                .lineLimit(1)
            if let label = label(for: row.mark) {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .help(row.detail)
    }

    @ViewBuilder
    private var footer: some View {
        switch list.state {
        case .running, .waitingForDisplays:
            EmptyView()
        case .completed:
            Text(L10n.string("run.done"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        case .stopped(let reason):
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string(
                    reason == .failures ? "run.stopped.failures" : "run.stopped.session"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    textButton(L10n.string("panel.retry"), action: onRetry)
                    textButton(L10n.string("run.use_as_is"), action: onAccept)
                }
            }
            .padding(.top, 2)
        }
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(Color.accentColor)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }

    private func symbol(for mark: RunMark) -> String {
        switch mark {
        case .pending: return "circle"
        case .done, .placed, .alreadySatisfied: return "checkmark.circle.fill"
        case .constrained: return "arrow.down.right.and.arrow.up.left.circle.fill"
        case .otherDesktop, .fullScreen: return "rectangle.on.rectangle.circle.fill"
        case .failed: return "xmark.circle.fill"
        }
    }

    private func color(for mark: RunMark) -> Color {
        switch mark {
        case .pending: return .secondary
        case .done, .placed, .alreadySatisfied: return .accentColor
        case .constrained, .otherDesktop, .fullScreen: return .secondary
        case .failed: return PanelPalette.warning
        }
    }

    private func label(for mark: RunMark) -> String? {
        switch mark {
        case .pending, .done, .placed: return nil
        case .alreadySatisfied: return L10n.string("outcome.already_satisfied")
        case .constrained: return L10n.string("run.mark.constrained")
        case .otherDesktop: return L10n.string("run.mark.other_desktop")
        case .fullScreen: return L10n.string("run.mark.full_screen")
        case .failed: return L10n.string("run.mark.failed")
        }
    }
}
