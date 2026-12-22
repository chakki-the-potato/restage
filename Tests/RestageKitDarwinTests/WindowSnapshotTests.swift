import Testing

@testable import RestageKitDarwin

@Test func aWindowTheAppKeepsButNeverDrawsIsUndrawn() {
    #expect(WindowSnapshot.isUndrawn(isOnCurrentSpace: true, isOnScreen: false, isListed: false))
}

@Test func aWindowOnScreenIsDrawnEvenWhenAccessibilityMissesIt() {
    #expect(!WindowSnapshot.isUndrawn(isOnCurrentSpace: true, isOnScreen: true, isListed: false))
}

@Test func aMinimizedOrHiddenWindowIsKeptBecauseAccessibilityListsIt() {
    #expect(!WindowSnapshot.isUndrawn(isOnCurrentSpace: true, isOnScreen: false, isListed: true))
}

@Test func aWindowOnAnotherSpaceIsKept() {
    #expect(!WindowSnapshot.isUndrawn(isOnCurrentSpace: false, isOnScreen: false, isListed: false))
}
