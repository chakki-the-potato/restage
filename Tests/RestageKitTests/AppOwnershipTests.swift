import Testing

@testable import RestageKit

private let installed: [String] = [
    "/Applications/Docker.app",
    "/Applications/Safari.app",
]

@Test func anAppNestedInsideAnInstalledAppBelongsToIt() {
    #expect(
        AppOwnership.owner(
            ofBundlePath: "/Applications/Docker.app/Contents/MacOS/Docker Desktop.app",
            installedPaths: installed) == "/Applications/Docker.app")
}

@Test func aSiblingThatSharesAPrefixIsNotOwned() {
    #expect(
        AppOwnership.owner(
            ofBundlePath: "/Applications/Docker.appendix/X.app",
            installedPaths: installed) == nil)
}

@Test func anAppIsNotNestedInItself() {
    #expect(
        AppOwnership.owner(ofBundlePath: "/Applications/Docker.app", installedPaths: installed)
            == nil)
    #expect(
        AppOwnership.owner(ofBundlePath: "/Applications/Docker.app/", installedPaths: installed)
            == nil)
}

@Test func theOwnerIsTheTopLevelInstalledApp() {
    let paths: [String] = [
        "/Applications/Docker.app/Contents/MacOS/Docker Desktop.app",
        "/Applications/Docker.app",
    ]
    #expect(
        AppOwnership.owner(
            ofBundlePath:
                "/Applications/Docker.app/Contents/MacOS/Docker Desktop.app/Contents/Frameworks/Helper.app",
            installedPaths: paths) == "/Applications/Docker.app")
}

@Test func anUnrelatedAppHasNoOwner() {
    #expect(
        AppOwnership.owner(ofBundlePath: "/Applications/Notes.app", installedPaths: installed)
            == nil)
}
