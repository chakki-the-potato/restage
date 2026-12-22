import Foundation
import RestageKit
import Testing

@testable import restage

@Test func savingKeepsAnExistingYmlFile() {
    let path = WorkspaceFiles.savePath(
        name: "dev", existing: "/tmp/restage-test/dev.yml", directory: "/tmp/restage-test")
    #expect(path == "/tmp/restage-test/dev.yml")
}

@Test func savingANewWorkspaceUsesYaml() {
    let path = WorkspaceFiles.savePath(name: "dev", existing: nil, directory: "/tmp/restage-test")
    #expect(path == "/tmp/restage-test/dev.yaml")
}

@MainActor
@Test func savingLeavesTheFileAloneWhenTheBackupFails() throws {
    let directory = NSTemporaryDirectory() + "restage-files-" + UUID().uuidString
    try FileManager.default.createDirectory(
        atPath: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: directory) }
    let path = directory + "/dev.yaml"
    try "original\n".write(toFile: path, atomically: true, encoding: .utf8)
    try "blocks the folder".write(
        toFile: WorkspaceBackups.directory(of: directory), atomically: true, encoding: .utf8)

    let failure = WorkspaceFiles.save(
        SettingDraft(
            name: "dev", hotkey: nil, hideOthers: false, autoArrange: false, createdAt: Date(),
            versions: []),
        to: path)

    #expect(failure != nil)
    #expect(try String(contentsOfFile: path, encoding: .utf8) == "original\n")
}
