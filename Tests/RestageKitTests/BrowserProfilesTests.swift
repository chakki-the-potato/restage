import CoreGraphics
import Foundation
import Testing

@testable import RestageKit

private let work = BrowserProfile(directory: "Default", name: "직장")
private let home = BrowserProfile(directory: "Profile 1", name: "Home")

@Test func localStateListsProfilesByFolder() throws {
    let json = """
    {"profile": {"info_cache": {"Profile 1": {"name": "Home"}, "Default": {"name": "직장"}}, "last_used": "Default"}}
    """
    #expect(try BrowserProfiles.parseLocalState(Data(json.utf8)) == [work, home])
}

@Test func titleSuffixNamesTheProfile() {
    #expect(BrowserProfiles.directory(
        ofWindowTitled: "Inbox - Aside - Home", browserName: "Aside", profiles: [work, home])
        == "Profile 1")
    #expect(BrowserProfiles.directory(
        ofWindowTitled: "Inbox - Aside", browserName: "Aside", profiles: [work, home])
        == "Default")
    #expect(BrowserProfiles.directory(
        ofWindowTitled: "Inbox - Chrome - Home", browserName: "Google Chrome",
        profiles: [work, home]) == "Profile 1")
    #expect(BrowserProfiles.directory(
        ofWindowTitled: "Inbox - Other - Home", browserName: "Google Chrome",
        profiles: [work, home]) == "Default")
    #expect(BrowserProfiles.directory(
        ofWindowTitled: "Inbox", browserName: "Aside", profiles: [work]) == "Default")
}

@Test func sameFrameWindowsAreToldApartByTitle() {
    let frame = CGRect(x: 0, y: 25, width: 800, height: 600)
    let windows = [
        TitledFrame(frame: frame, title: "Inbox - Aside - 직장"),
        TitledFrame(frame: frame, title: "News - Aside - Home"),
    ]
    #expect(BrowserProfiles.directory(
        ofWindowAt: frame, named: "News", among: windows, browserName: "Aside",
        profiles: [work, home]) == "Profile 1")
    #expect(BrowserProfiles.directory(
        ofWindowAt: frame, named: nil, among: windows, browserName: "Aside",
        profiles: [work, home]) == nil)
}

@Test func aSavedProfileThatIsGoneIsMissing() {
    #expect(BrowserProfiles.scope(saved: nil, known: [work]) == .any)
    #expect(BrowserProfiles.scope(saved: "Profile 1", known: [work, home]) == .only("Profile 1"))
    #expect(BrowserProfiles.scope(saved: "Profile 2", known: [work, home]) == .missing("Profile 2"))
}
