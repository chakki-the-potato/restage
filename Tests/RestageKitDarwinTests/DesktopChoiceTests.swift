import Testing

@testable import RestageKitDarwin

private func display(current: Int, _ spaces: [(Int, Bool)]) -> DisplaySpaces {
    DisplaySpaces(
        display: "main", current: current,
        all: spaces.map { DisplaySpaces.Space(id: $0.0, isFullScreen: $0.1, tileWindows: []) })
}

@Test func aDesktopStaysHome() {
    #expect(DesktopChoice.home(of: display(current: 2, [(1, false), (2, false), (9, true)])) == 2)
}

@Test func aFullScreenSpaceGivesWayToTheFirstDesktop() {
    #expect(DesktopChoice.home(of: display(current: 9, [(1, false), (2, false), (9, true)])) == 1)
}

@Test func aFullScreenSpaceStaysWhenThereIsNoDesktop() {
    #expect(DesktopChoice.home(of: display(current: 9, [(9, true)])) == 9)
}

@Test func anUnknownCurrentSpaceStays() {
    #expect(DesktopChoice.home(of: display(current: -1, [(1, false)])) == -1)
}
