import Testing
import Foundation
@testable import RestageKit

private func makeTemporaryDirectory() throws -> String {
    let path = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-registry-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    return path.path
}

private func write(_ yaml: String, to directory: String, as fileName: String) throws {
    try yaml.write(
        toFile: directory + "/" + fileName, atomically: true, encoding: .utf8)
}

private let laptopOnly = DisplayConfiguration(kinds: [.laptop])
private let laptopAndHorizontal = DisplayConfiguration(kinds: [.laptop, .horizontal])

private let validConfig = """
format: 2
workspace: dev
versions:
  - configuration: L
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: safari, cell: left-half}
          - {type: app, app: notion, cell: right-half}
"""

private let twoScreenConfig = """
format: 2
workspace: split
versions:
  - configuration: L+H
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: safari, cell: left-half}
      - kind: H
        area: [2560, 1440]
        center: [756, -720]
        items:
          - {type: app, app: iterm, cell: full}
"""

@Test func resolvesBareNameToDirectoryFile() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")

    let registry = WorkspaceRegistry(directory: directory)
    #expect(try registry.resolve("dev") == directory + "/dev.yaml")
}

@Test func treatsArgumentWithSlashAsPath() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")

    let registry = WorkspaceRegistry(directory: directory)
    #expect(try registry.resolve(directory + "/dev.yaml") == directory + "/dev.yaml")
}

@Test func treatsYAMLSuffixAsPath() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    let registry = WorkspaceRegistry(directory: directory)
    #expect(try registry.resolve("dev.yaml") == "dev.yaml")
    #expect(try registry.resolve("dev.yml") == "dev.yml")
}

@Test func expandsTildeInPath() throws {
    let registry = WorkspaceRegistry(directory: "/tmp/unused")
    let resolved = try registry.resolve("~/somewhere/dev.yaml")
    #expect(!resolved.hasPrefix("~"))
    #expect(resolved.hasSuffix("/somewhere/dev.yaml"))
}

@Test func reportsMissingDirectory() {
    let registry = WorkspaceRegistry(directory: "/nonexistent/restage-dir")
    #expect(throws: ConfigError.self) { try registry.resolve("dev") }
}

@Test func reportsMissingWorkspaceWithAvailableNames() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")
    try write(twoScreenConfig, to: directory, as: "split.yaml")

    let registry = WorkspaceRegistry(directory: directory)
    do {
        _ = try registry.resolve("devv")
        Issue.record("no error was raised")
    } catch let error as ConfigError {
        let text = "\(error)"
        #expect(text.contains("devv"))
        #expect(text.contains("dev"))
        #expect(text.contains("split"))
    }
}

@Test func listsEntriesSortedByName() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(twoScreenConfig, to: directory, as: "split.yaml")
    try write(validConfig, to: directory, as: "dev.yaml")

    let entries = try WorkspaceRegistry(directory: directory).list(current: laptopOnly)
    #expect(entries.map(\.name) == ["dev", "split"])
}

@Test func listCountsScreensAndItems() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")
    try write(twoScreenConfig, to: directory, as: "split.yaml")

    let laptop = try WorkspaceRegistry(directory: directory).list(current: laptopOnly)
    #expect(laptop[0].summary?.screenCount == 1)
    #expect(laptop[0].summary?.itemCount == 2)
    #expect(laptop[1].summary?.screenCount == 1)
    #expect(laptop[1].summary?.itemCount == 2)
    #expect(laptop[1].current?.origin == .auto(source: laptopAndHorizontal))
    #expect(laptop.allSatisfy { $0.error == nil })

    let desk = try WorkspaceRegistry(directory: directory).list(current: laptopAndHorizontal)
    #expect(desk[0].summary == nil)
    #expect(desk[1].summary?.screenCount == 2)
    #expect(desk[1].summary?.itemCount == 2)
}

@Test func listHasNoSummaryWhenTheDisplaysAreUnknown() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")

    let entries = try WorkspaceRegistry(directory: directory).list(current: nil)
    #expect(entries[0].summary == nil)
    #expect(entries[0].error == nil)
}

@Test func listShowsAnOlderFileAsAnError() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write("""
    workspace: old
    screens:
      - id: main
        items:
          - {type: app, app: safari, slot: full}
    """, to: directory, as: "old.yaml")

    let entries = try WorkspaceRegistry(directory: directory).list(current: laptopOnly)
    #expect(entries.map(\.name) == ["old"])
    #expect(entries[0].summary == nil)
    #expect(entries[0].error == ConfigError.outdatedFormat.description)
}

@Test func listKeepsBrokenConfigsWithError() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")
    try write("""
    format: 2
    workspace: broken
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items: [{type: app, app: safari, cell: nonsense}]
    """, to: directory, as: "broken.yaml")

    let entries = try WorkspaceRegistry(directory: directory).list(current: laptopOnly)
    #expect(entries.map(\.name) == ["broken", "dev"])
    #expect(entries[0].error != nil)
    #expect(entries[0].summary == nil)
    #expect(entries[1].error == nil)
}

@Test func listRecognizesBothYAMLExtensions() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "a.yaml")
    try write(validConfig, to: directory, as: "b.yml")

    let entries = try WorkspaceRegistry(directory: directory).list(current: laptopOnly)
    #expect(entries.map(\.name) == ["a", "b"])
}

@Test func listIgnoresNonYAMLFiles() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yaml")
    try write("not yaml", to: directory, as: "README.md")

    let entries = try WorkspaceRegistry(directory: directory).list(current: laptopOnly)
    #expect(entries.map(\.name) == ["dev"])
}

@Test func listIsEmptyForEmptyDirectory() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    #expect(try WorkspaceRegistry(directory: directory).list(current: laptopOnly).isEmpty)
}

@Test func listReportsMissingDirectory() {
    #expect(throws: ConfigError.self) {
        try WorkspaceRegistry(directory: "/nonexistent/restage-dir").list(current: laptopOnly)
    }
}

@Test func listShowsOneEntryWhenBothExtensionsShareAName() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(atPath: directory) }
    try write(validConfig, to: directory, as: "dev.yml")
    try write(validConfig, to: directory, as: "dev.yaml")

    let registry = WorkspaceRegistry(directory: directory)
    let entries = try registry.list(current: nil)

    #expect(entries.map(\.name) == ["dev"])
    #expect(entries.first?.path == (try registry.resolve("dev")))
}
