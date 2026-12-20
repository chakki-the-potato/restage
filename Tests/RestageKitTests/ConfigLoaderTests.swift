import Testing
import Foundation
@testable import RestageKit

private func load(_ yaml: String) throws -> WorkspaceConfig {
    try ConfigLoader.validated(WorkspaceConfig.decode(yaml: yaml))
}

@Test func acceptsValidConfig() throws {
    let config = try load("""
    format: 2
    workspace: dev
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            anchor: cursor
            items:
              - {type: app, app: cursor, cell: left-half}
              - {type: app, app: iterm, cell: right-half}
    """)
    #expect(config.versions.count == 1)
    #expect(config.versions[0].screens.count == 1)
}

@Test func rejectsEmptyVersions() {
    #expect(throws: ConfigError.self) {
        try load("""
        format: 2
        workspace: dev
        versions: []
        """)
    }
}

@Test func rejectsVersionWithoutItems() {
    #expect(throws: ConfigError.self) {
        try load("""
        format: 2
        workspace: dev
        versions:
          - configuration: L
            editedAt: 2026-12-20T09:00:00Z
            screens:
              - kind: L
                area: [1512, 982]
                center: [756, 491]
                items: []
        """)
    }
}

@Test func acceptsAnEmptyScreenNextToAFullOne() throws {
    let config = try load("""
    format: 2
    workspace: dev
    versions:
      - configuration: L+H
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items: []
          - kind: H
            area: [2560, 1440]
            center: [2792, 0]
            items: [{type: app, app: safari}]
    """)
    #expect(config.versions[0].screens[0].items.isEmpty)
}

@Test func rejectsConfigurationThatDoesNotMatchScreens() {
    #expect(throws: ConfigError.self) {
        try load("""
        format: 2
        workspace: dev
        versions:
          - configuration: L+H
            editedAt: 2026-12-20T09:00:00Z
            screens:
              - kind: L
                area: [1512, 982]
                center: [756, 491]
                items: [{type: app, app: safari}]
        """)
    }
}

@Test func rejectsTwoVersionsForOneConfiguration() {
    #expect(throws: ConfigError.self) {
        try load("""
        format: 2
        workspace: dev
        versions:
          - configuration: L
            editedAt: 2026-12-20T09:00:00Z
            screens:
              - kind: L
                area: [1512, 982]
                center: [756, 491]
                items: [{type: app, app: safari}]
          - configuration: L
            editedAt: 2026-12-19T09:00:00Z
            screens:
              - kind: L
                area: [1512, 982]
                center: [756, 491]
                items: [{type: app, app: iterm}]
        """)
    }
}

@Test func rejectsAnchorNotInItems() {
    #expect(throws: ConfigError.self) {
        try load("""
        format: 2
        workspace: dev
        versions:
          - configuration: L
            editedAt: 2026-12-20T09:00:00Z
            screens:
              - kind: L
                area: [1512, 982]
                center: [756, 491]
                anchor: notion
                items: [{type: app, app: safari}]
        """)
    }
}

@Test func acceptsAnchorPointingToBrowserItem() throws {
    let config = try load("""
    format: 2
    workspace: dev
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            anchor: chrome
            items:
              - type: browser
                app: chrome
                tabs: [https://example.com]
    """)
    #expect(config.versions[0].screens[0].anchor == AppID("chrome"))
}

@Test func reportsMissingFile() {
    #expect(throws: ConfigError.self) {
        try ConfigLoader.load(path: "/nonexistent/path/to/workspace.yaml")
    }
}

@Test func loadsFromFile() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("restage-config-test", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let file = directory.appendingPathComponent("workspace.yaml")
    try """
    format: 2
    workspace: dev
    versions:
      - configuration: L
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items: [{type: app, app: safari, cell: left-half}]
    """.write(to: file, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: directory) }

    let config = try ConfigLoader.load(path: file.path)
    #expect(config.workspace == "dev")
}
