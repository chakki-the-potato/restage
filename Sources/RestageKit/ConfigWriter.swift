import CoreGraphics

public enum ConfigWriter {
    public static func yaml(for setting: SettingDraft) -> String {
        var lines: [String] = [
            "format: \(WorkspaceConfig.currentFormat)",
            "workspace: \(scalar(setting.name))",
        ]
        if let hotkey = setting.hotkey {
            lines.append("hotkey: \(scalar(hotkey))")
        }
        if setting.hideOthers {
            lines.append("hideOthers: true")
        }
        if setting.autoArrange {
            lines.append("autoArrange: true")
        }
        if let createdAt = setting.createdAt {
            lines.append("createdAt: \(scalar(EditedAt.text(from: createdAt)))")
        }
        lines.append("versions:")

        for (index, version) in setting.versions.enumerated() {
            if index > 0 { lines.append("") }
            lines.append(contentsOf: versionLines(version))
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func versionLines(_ version: VersionDraft) -> [String] {
        var lines: [String] = [
            "  - configuration: \(version.configuration)",
            "    editedAt: \(scalar(EditedAt.text(from: version.editedAt)))",
        ]
        if !version.uncheckedApps.isEmpty {
            lines.append("    uncheckedApps: [\(version.uncheckedApps.map(scalar).joined(separator: ", "))]")
        }
        lines.append("    screens:")
        for screen in version.screens {
            lines.append("      - kind: \(screen.kind.rawValue)")
            lines.append("        area: \(pair(screen.area.width, screen.area.height))")
            lines.append("        center: \(pair(screen.center.x, screen.center.y))")
            if screen.mode == .fullscreen {
                lines.append("        mode: \(ScreenMode.fullscreen.rawValue)")
            }
            if let anchor = screen.anchor {
                lines.append("        anchor: \(scalar(anchor))")
            }
            guard !screen.items.isEmpty else {
                lines.append("        items: []")
                continue
            }
            lines.append("        items:")
            lines.append(contentsOf: screen.items.flatMap(itemLines))
        }
        return lines
    }

    private static func pair(_ first: CGFloat, _ second: CGFloat) -> String {
        numbers([Double(first), Double(second)])
    }

    static func numbers(_ values: [Double]) -> String {
        let texts: [String] = values.map { value in
            value == value.rounded() ? String(Int(value)) : String(value)
        }
        return "[\(texts.joined(separator: ", "))]"
    }

    private static func itemLines(_ item: ItemDraft) -> [String] {
        switch item.kind {
        case .app(let title):
            var fields = ["type: app", "app: \(scalar(item.app))"]
            if let slot = item.slot { fields.append("cell: \(slot.rawValue)") }
            if let frame = item.frame { fields.append("frame: \(numbers(frame.values))") }
            if let title { fields.append("title: \(scalar(title))") }
            if let open = item.open { fields.append("open: \(scalar(open))") }
            if item.fullscreen { fields.append("fullscreen: true") }
            return ["          - {\(fields.joined(separator: ", "))}"]

        case .browser(let tabs):
            var lines = [
                "          - type: browser",
                "            app: \(scalar(item.app))",
            ]
            if let profile = item.profile { lines.append("            profile: \(scalar(profile))") }
            if let window = item.window, window != .existing {
                lines.append("            window: \(window.rawValue)")
            }
            if let slot = item.slot { lines.append("            cell: \(slot.rawValue)") }
            if let frame = item.frame {
                lines.append("            frame: \(numbers(frame.values))")
            }
            if item.fullscreen { lines.append("            fullscreen: true") }
            if !tabs.isEmpty {
                lines.append("            tabs:")
                lines.append(contentsOf: tabs.map { "              - \(scalar($0))" })
            }
            return lines
        }
    }

    static func scalar(_ text: String) -> String {
        isPlainSafe(text) ? text : quoted(text)
    }

    private static let reservedWords: Set<String> = [
        "true", "false", "yes", "no", "on", "off", "null", "none", "~",
    ]

    private static func isPlainSafe(_ text: String) -> Bool {
        guard let first = text.first, let last = text.last else { return false }
        guard !reservedWords.contains(text.lowercased()) else { return false }
        guard Double(text) == nil else { return false }
        guard !first.isWhitespace, !last.isWhitespace else { return false }
        guard first.isLetter || first.isNumber else { return false }
        return text.allSatisfy { character in
            character.isLetter || character.isNumber || character == " "
                || character == "." || character == "_" || character == "-"
        }
    }

    private static func quoted(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
