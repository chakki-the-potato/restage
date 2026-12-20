import Foundation
import RestageKit
import RestageKitDarwin

@MainActor
enum ListCommand {
    static func run() -> Int32 {
        let entries: [WorkspaceEntry]
        do {
            entries = try WorkspaceRegistry().list(current: DisplayCatalog.current()?.configuration)
        } catch {
            print(error)
            return 2
        }

        guard !entries.isEmpty else {
            print(L10n.string("cli.list.empty", WorkspaceRegistry.defaultDirectory))
            return 0
        }

        let covered: [String] = entries.map(versions(of:))
        let versionsWidth: Int = max("VERSIONS".count, covered.map(\.count).max() ?? 0) + 2
        print(
            pad("NAME", 16) + padLeft("SCREENS", 8) + padLeft("ITEMS", 7) + "  "
            + pad("VERSIONS", versionsWidth) + "STATUS")
        print(String(repeating: "-", count: 80))
        for (entry, versions) in zip(entries, covered) {
            print(
                pad(entry.name, 16)
                + padLeft(entry.summary.map { String($0.screenCount) } ?? "-", 8)
                + padLeft(entry.summary.map { String($0.itemCount) } ?? "-", 7)
                + "  " + pad(versions, versionsWidth) + status(of: entry))
        }
        return entries.contains { $0.error != nil } ? 1 : 0
    }

    private static func versions(of entry: WorkspaceEntry) -> String {
        guard !entry.versions.isEmpty else { return "-" }
        return entry.versions.map { picked in
            guard case .auto = picked.origin else { return picked.configuration.key }
            return L10n.string("cli.list.auto", picked.configuration.key)
        }.joined(separator: ", ")
    }

    private static func status(of entry: WorkspaceEntry) -> String {
        if let error = entry.error { return error }
        return entry.summary == nil ? L10n.string("run.no_version.title") : "ok"
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text + String(repeating: " ", count: max(1, width - text.count))
    }

    private static func padLeft(_ text: String, _ width: Int) -> String {
        String(repeating: " ", count: max(1, width - text.count)) + text
    }
}
