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
