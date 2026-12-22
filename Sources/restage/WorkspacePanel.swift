import AppKit
import RestageBrand
import RestageKit
import RestageKitDarwin
import SwiftUI

struct WorkspacePanel: View {
    @ObservedObject var store: PanelStore
    @StateObject private var language = LanguageSetting()

    let dismiss: () -> Void
    let reopen: () -> Void
    let presentMenu: ([PanelMenu.Item], CGRect) -> Void
    let onQuit: () -> Void

    @State private var anchors: [String: CGRect] = [:]
    private var isBusy: Bool { store.runs.runningName != nil || store.isClosingWindows }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .frame(width: 320)
        .background(Color(nsColor: .windowBackgroundColor))
        .onPreferenceChange(MenuAnchorKey.self) { anchors = $0 }
        .onExitCommand { dismiss() }
    }

    private static let optionsAnchor = "__options"

    private func cardMenuItems(_ item: PanelStore.Item) -> [PanelMenu.Item] {
        [
            PanelMenu.Item(title: L10n.string("card.menu.rename"), symbol: "pencil.line") {
                act { rename(item.name) }
            },
            PanelMenu.Item(title: L10n.string("card.menu.change_shortcut"), symbol: "keyboard") {
                act { setHotkey(for: item) }
            },
            PanelMenu.Item(title: L10n.string("card.menu.reveal"), symbol: "doc.text") {
                act { WorkspaceFiles.revealInFinder(item.name) }
            },
            PanelMenu.separator(),
            PanelMenu.Item(
                title: L10n.string("card.menu.delete"), symbol: "trash", isDestructive: true
            ) {
                act {
                    SettingActions.deleteSetting(
                        item.name, isRunning: store.runs.isBusy(item.name))
                }
            },
        ]
    }

    private var optionsMenuItems: [PanelMenu.Item] {
        var items: [PanelMenu.Item] = []
        if store.loginItemSupported {
            items.append(
                PanelMenu.Item(
                    title: L10n.string("options.open_at_login"), symbol: "arrow.up.forward.app",
                    isChecked: store.loginItemEnabled, keepsPanelOpen: true
                ) {
                    store.toggleLoginItem()
                })
        }
        items.append(PanelMenu.separator())
        items.append(PanelMenu.header(L10n.string("options.appearance")))
        for appearance in AppAppearance.allCases {
            items.append(
                PanelMenu.Item(
                    title: L10n.string(appearance.titleKey), symbol: appearance.symbol,
                    isChecked: AppearanceSetting.current == appearance, isEnabled: !isBusy,
                    keepsPanelOpen: true
                ) {
                    AppearanceSetting.current = appearance
                })
        }
        items.append(PanelMenu.separator())
        items.append(
            PanelMenu.Item(
                title: L10n.string("options.cycle_hotkey"),
                symbol: "arrow.triangle.2.circlepath", isEnabled: !isBusy
            ) {
                act { setCycleHotkey() }
            })
        items.append(
            PanelMenu.Item(
                title: L10n.string("options.check_updates"), symbol: "arrow.down.circle"
            ) {
                checkForUpdate()
            })
        items.append(
            PanelMenu.Item(title: L10n.string("options.open_config_folder"), symbol: "folder") {
                act { WorkspaceFiles.revealConfigFolder(); return nil }
            })
        items.append(PanelMenu.separator())
        items.append(
            PanelMenu.Item(title: L10n.string("options.quit"), symbol: "power") { onQuit() })
        return items
    }

    private var header: some View {
        HStack(spacing: 8) {
            BrandMarkGlyph()
                .foregroundStyle(.primary)
            Text("restage")
                .font(.system(size: 13, weight: .semibold))
            Text("v\(AppVersion.current)")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
            Spacer()
            Button {
                guard let anchor = anchors[Self.optionsAnchor] else { return }
                presentMenu(optionsMenuItems, anchor)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .menuAnchor(Self.optionsAnchor)
            .help(L10n.string("panel.settings"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !store.accessibilityGranted { permissionBanner }
            if let cycleWarning = store.cycleWarning { notice(cycleWarning) }
            if let listError = store.listError {
                notice(listError)
            } else if store.items.isEmpty {
                emptyState
            } else {
                ForEach(store.items) { item in card(item) }
                createButton
            }
            bottomRow
        }
        .padding(12)
    }

    private func card(_ item: PanelStore.Item) -> some View {
        WorkspaceCard(
            item: item,
            isRunning: store.runs.isBusy(item.name),
            isBusy: store.isClosingWindows,
            progress: store.runs.isBusy(item.name) ? store.runs.progress : nil,
            message: store.runs.messages[item.name],
            list: store.runs.list(for: item.name),
            onRun: { store.run(item.name) },
            onAccept: { store.runs.accept(item.name) },
            onEdit: { act { editWorkspace(item.name) } },
            onToggleActions: {
                guard let anchor = anchors[item.name] else { return }
                presentMenu(cardMenuItems(item), anchor)
            },
            onDismissMessage: { store.runs.dismissMessage(for: item.name) },
            onShowVersion: { version in
                act {
                    VersionEditorDialog.open(version, of: item.name, editing: false) {
                        store.runs.isBusy(item.name)
                    }
                }
            },
            onEditVersion: { version in
                act {
                    VersionEditorDialog.open(version, of: item.name, editing: true) {
                        store.runs.isBusy(item.name)
                    }
                }
            },
            onDeleteVersion: { version in
                act {
                    SettingActions.deleteVersion(
                        version.configuration, of: item.name,
                        isRunning: store.runs.isBusy(item.name))
                }
            },
            onUpdate: {
                store.runs.dismissMessage(for: item.name)
                act {
                    NewWorkspaceDialog.update(name: item.name) { store.runs.isBusy(item.name) }
                    return nil
                }
            },
            isAutoArrange: store.autoArrange.owner == item.name,
            canUndo: store.autoArrange.undo?.setting == item.name,
            onToggleAutoArrange: { isOn in
                if let failure = AutoArrangeSetting.set(isOn, for: item.name) {
                    Prompt.message(L10n.string("dialog.failed.title"), failure)
                }
                store.reload()
            },
            onUndo: { store.autoArrange.undoLast() })
    }

    private var createButton: some View {
        Button(action: create) {
            HStack(spacing: 11) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 21)
                    .foregroundStyle(.secondary)
                Text(L10n.string("panel.new_from_current"))
                    .font(.system(size: 12))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(0.20), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .padding(.top, 2))
        .disabled(isBusy)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            LayoutGlyph(shape: .leftRight)
                .scaleEffect(2.6)
                .frame(width: 46, height: 34)
                .padding(.bottom, 4)
            VStack(spacing: 3) {
                Text(L10n.string("panel.empty.title"))
                    .font(.system(size: 12, weight: .semibold))
                Text(L10n.string("panel.empty.body"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: create) {
                Text(L10n.string("panel.empty.button"))
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private var permissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundStyle(PanelPalette.warning)
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.string("panel.permission.title"))
                    .font(.system(size: 12, weight: .semibold))
                Text(L10n.string("panel.permission.body"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: openAccessibilitySettings) {
                Text(L10n.string("panel.permission.button"))
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(PanelPalette.warning.opacity(0.12)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(PanelPalette.warning.opacity(0.28), lineWidth: 1))
    }

    private var bottomRow: some View {
        HStack {
            closeWindowsButton
            Spacer()
            LanguagePill(setting: language)
                .disabled(isBusy)
        }
        .padding(.top, 2)
    }

    private var closeWindowsButton: some View {
        Button(action: closeWindows) {
            HStack(spacing: 5) {
                Image(systemName: "xmark.circle")
                    .font(.system(size: 11))
                Text(L10n.string("close.button"))
                    .font(.system(size: 11))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .help(L10n.string("close.help"))
    }

    private func closeWindows() {
        dismiss()
        store.isClosingWindows = true
        Task { @MainActor in
            await CloseWindowsDialog.run()
            store.isClosingWindows = false
            reopen()
        }
    }

    private func notice(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }

    private func create() {
        act {
            NewWorkspaceDialog.run { store.runs.isBusy($0) }
            return nil
        }
    }

    private func openAccessibilitySettings() {
        act {
            _ = AccessibilityPermission.requestIfNeeded()
            if let url = URL(string: AccessibilityPermission.settingsDeepLink) {
                NSWorkspace.shared.open(url)
            }
            return nil
        }
    }

    private func act(_ operation: @escaping () -> String?) {
        dismiss()
        DispatchQueue.main.async {
            if let failure = operation() {
                Prompt.message(L10n.string("dialog.failed.title"), failure)
            }
            store.reload()
            reopen()
        }
    }

    private func editWorkspace(_ name: String) -> String? {
        guard let displays = DisplayCatalog.current() else {
            return L10n.string("error.display.unavailable")
        }
        var existing: WorkspaceDraft
        do {
            let path = try WorkspaceRegistry().resolve(name)
            let config = try ConfigLoader.load(path: path)
            guard let picked = VersionPicker.pick(from: config, for: displays.configuration)
            else { return RunPreparation.noVersionMessage }
            existing = DraftFromConfig.draft(from: config, version: picked.version)
        } catch {
            return L10n.string("error.read_failed", name, "\(error)")
        }
        existing.name = name

        guard case .saved(let edited) = DraftDialog.edit(
            existing, title: L10n.string("dialog.edit.title", name))
        else { return nil }
        guard !store.runs.isBusy(name) else { return L10n.string("run.busy") }

        guard edited.name != name else {
            return SettingSaver.save(edited, prompt: .none).failure
        }
        if let reason = WorkspaceName.validate(edited.name) { return reason }
        guard !WorkspaceFiles.exists(edited.name) else {
            return L10n.string("error.file.name_taken", edited.name)
        }
        if let reason = SettingActions.rename(name, to: edited.name) { return reason }
        return SettingSaver.save(edited, prompt: .none).failure
    }

    private func checkForUpdate() {
        dismiss()
        Task { @MainActor in
            switch await UpdateChecker.check(current: AppVersion.current) {
            case .upToDate(let version):
                Prompt.message(
                    L10n.string("update.current.title"),
                    L10n.string("update.current.body", "\(version)"))
            case .available(let latest, let url):
                announce(latest: latest, page: url)
            case .failed(let reason):
                Prompt.message(L10n.string("update.failed.title"), reason)
            }
            reopen()
        }
    }

    private func announce(latest: SemanticVersion, page: String) {
        let title = L10n.string("update.available.title", "\(latest)")
        let current = AppVersion.current

        guard InstallSource.current == .elsewhere else {
            Prompt.message(
                title,
                L10n.string("update.available.body.homebrew", current, InstallSource.formula))
            return
        }
        if Prompt.confirmDestructive(
            title: title,
            body: L10n.string("update.available.body", current),
            confirmTitle: L10n.string("update.available.confirm"), destructive: false),
           let url = URL(string: page) {
            NSWorkspace.shared.open(url)
        }
    }

    private func rename(_ name: String) -> String? {
        guard let typed = Prompt.text(
            title: L10n.string("dialog.rename.title"),
            body: L10n.string("dialog.rename.body", name), initial: name)
        else { return nil }
        return SettingActions.rename(name, to: typed)
    }

    private func setHotkey(for item: PanelStore.Item) -> String? {
        switch HotkeyRecorder.record(workspace: item.name, current: item.hotkeySpec) {
        case .set(let spec):
            return WorkspaceFiles.setHotkey(spec.configString, for: item.name)
        case .cleared:
            return WorkspaceFiles.setHotkey(nil, for: item.name)
        case .cancelled:
            return nil
        }
    }

    private func setCycleHotkey() -> String? {
        switch HotkeyRecorder.record(
            workspace: L10n.string("options.cycle_hotkey_title"), current: CycleSettings.spec
        ) {
        case .set(let spec):
            CycleSettings.hotkey = spec.configString
        case .cleared:
            CycleSettings.hotkey = nil
        case .cancelled:
            break
        }
        return nil
    }
}

private struct BrandMarkGlyph: View {
    private static let side: CGFloat = 14
    private static let lineWidth: CGFloat = 1.25

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let slots = BrandMark.slots(
                in: rect, cornerRatio: 0.085, gapRatio: BrandMark.expandedGapRatio)
            let primary = Path(BrandMark.path([slots.primary], cornerRadius: slots.cornerRadius))
            context.fill(primary, with: .foreground)

            let secondary = Path(
                BrandMark.path(
                    slots.secondary, cornerRadius: slots.cornerRadius, inset: Self.lineWidth / 2))
            context.stroke(secondary, with: .foreground, lineWidth: Self.lineWidth)
        }
        .frame(width: Self.side, height: Self.side)
        .accessibilityHidden(true)
    }
}
