import Testing
@testable import RestageKit

private let config = """
    # morning setup
    workspace: dev
    hotkey: "ctrl+alt+cmd+1"
    format: 2
    versions:
      - configuration: L    # laptop
        editedAt: 2026-12-20T09:00:00Z
        screens:
          - kind: L
            area: [1512, 982]
            center: [756, 491]
            items:
              - {type: app, app: Safari, cell: left-half}
    """

@Test func replacesTheWorkspaceLine() {
    let updated = WorkspaceNameLine.apply("writing", to: config)
    #expect(updated.components(separatedBy: "\n")[1] == "workspace: writing")
    #expect(!updated.contains("workspace: dev"))
}

@Test func quotesNamesThatNeedQuoting() throws {
    let updated = WorkspaceNameLine.apply("작업 (오전)", to: config)
    #expect(updated.components(separatedBy: "\n")[1] == #"workspace: "작업 (오전)""#)
    #expect(try WorkspaceConfig.decode(yaml: updated).workspace == "작업 (오전)")
}

@Test func leavesOtherLinesUntouched() {
    let original = config.components(separatedBy: "\n")
    let updated = WorkspaceNameLine.apply("writing", to: config).components(separatedBy: "\n")
    #expect(updated.count == original.count)
    for (index, line) in original.enumerated() where index != 1 {
        #expect(updated[index] == line)
    }
}

@Test func insertsTheWorkspaceLineWhenMissing() throws {
    let withoutName = """
        format: 2
        versions:
          - configuration: L
            editedAt: 2026-12-20T09:00:00Z
            screens:
              - kind: L
                area: [1512, 982]
                center: [756, 491]
                items:
                  - {type: app, app: Safari}
        """
    let updated = WorkspaceNameLine.apply("dev", to: withoutName)
    #expect(updated == "workspace: dev\n" + withoutName)
    #expect(try WorkspaceConfig.decode(yaml: updated).workspace == "dev")
}
