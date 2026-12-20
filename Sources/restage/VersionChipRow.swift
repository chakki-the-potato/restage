import RestageKit
import SwiftUI

struct VersionChipRow: View {
    let versions: [PickedVersion]
    let current: PickedVersion?
    let isEnabled: Bool
    let canDelete: Bool
    let onRun: () -> Void
    let onShow: (PickedVersion) -> Void
    let onEdit: (PickedVersion) -> Void
    let onDelete: (PickedVersion) -> Void
    let onUpdate: () -> Void

    private var chips: [PickedVersion] {
        guard let current, case .lidClosed = current.origin else { return versions }
        return versions + [current]
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(chips.enumerated()), id: \.offset) { _, version in
                chip(version)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.bottom, 8)
    }

    private func chip(_ version: PickedVersion) -> some View {
        let isCurrent: Bool = version == current
        return Button {
            if isCurrent { onRun() } else { onShow(version) }
        } label: {
            HStack(spacing: 3) {
                ConfigurationGlyph(configuration: version.configuration, isProminent: isCurrent)
                marker(version.origin)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isCurrent ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05)))
            .overlay(border(version.origin, isCurrent: isCurrent))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isCurrent && !isEnabled)
        .contextMenu {
            if isCurrent {
                Button(L10n.string("chip.update"), action: onUpdate)
                    .disabled(!isEnabled)
            }
            Button(L10n.string("chip.edit")) { onEdit(version) }
            if version.origin == .manual {
                Divider()
                Button(L10n.string("chip.delete")) { onDelete(version) }
                    .disabled(!canDelete)
            }
        }
        .help(VersionChipLabel.text(version) + "\n" + L10n.string(isCurrent ? "chip.current" : "chip.other"))
    }

    @ViewBuilder
    private func marker(_ origin: VersionOrigin) -> some View {
        switch origin {
        case .manual:
            EmptyView()
        case .auto:
            Image(systemName: "sparkles")
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
        case .lidClosed:
            Image(systemName: "laptopcomputer.slash")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
    }

    private func border(_ origin: VersionOrigin, isCurrent: Bool) -> some View {
        let color: Color = isCurrent ? Color.accentColor : Color.primary.opacity(0.18)
        let dash: [CGFloat] = origin == .manual ? [] : [2, 2]
        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: dash))
    }
}

enum VersionChipLabel {
    static func text(_ version: PickedVersion) -> String {
        let key: String = version.configuration.key
        switch version.origin {
        case .manual:
            return L10n.string("chip.manual", key)
        case .auto(let source):
            return L10n.string("chip.auto", key, source.key)
        case .lidClosed(let source):
            return L10n.string("chip.lid_closed", key, source.key)
        }
    }
}
