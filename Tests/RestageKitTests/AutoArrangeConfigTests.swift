import Foundation
import Testing

@testable import RestageKit

private let created = Date(timeIntervalSince1970: 1_800_000_000)

private func screen() -> ScreenDraft {
    ScreenDraft(
        kind: .laptop, area: CGSize(width: 1512, height: 982), center: CGPoint(x: 756, y: 491),
        items: [.app("Safari", slot: .full)])
}

private func setting(autoArrange: Bool, createdAt: Date?) -> SettingDraft {
    SettingDraft(
        name: "dev", hotkey: nil, hideOthers: false, autoArrange: autoArrange,
        createdAt: createdAt, versions: [VersionDraft(editedAt: created, screens: [screen()])])
}

@Test func autoArrangeAndCreatedAtRoundTripThroughTheFile() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-auto-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let path = directory.appendingPathComponent("dev.yaml").path

    try ConfigWriter.yaml(for: setting(autoArrange: true, createdAt: created))
        .write(toFile: path, atomically: true, encoding: .utf8)
    let config = try ConfigLoader.load(path: path)

    #expect(config.autoArrange)
    #expect(config.createdAt == created)
    #expect(DraftFromConfig.setting(from: config) == setting(autoArrange: true, createdAt: created))
}

@Test func autoArrangeOffAndNoCreatedAtWriteNoLines() throws {
    let yaml = ConfigWriter.yaml(for: setting(autoArrange: false, createdAt: nil))
    let config = try WorkspaceConfig.decode(yaml: yaml)

    #expect(!yaml.contains("autoArrange"))
    #expect(!yaml.contains("createdAt"))
    #expect(!config.autoArrange)
    #expect(config.createdAt == nil)
}

@Test func anUnreadableCreatedAtIsAnError() {
    let yaml = ConfigWriter.yaml(for: setting(autoArrange: false, createdAt: nil))
        .replacingOccurrences(of: "workspace: dev", with: "workspace: dev\ncreatedAt: yesterday")

    #expect {
        try WorkspaceConfig.decode(yaml: yaml)
    } throws: { error in
        guard case ConfigError.invalidDate(let text) = error else { return false }
        return text == "yesterday"
    }
}
