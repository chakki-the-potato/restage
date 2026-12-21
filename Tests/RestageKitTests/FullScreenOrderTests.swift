import Testing

@testable import RestageKit

@Test func noWindowLeavesWhenNoneIsFullScreenYet() {
    #expect(FullScreenOrder.leaving([nil, nil, nil]).isEmpty)
}

@Test func windowsAlreadyInTheSavedOrderStay() {
    #expect(FullScreenOrder.leaving([2, 3, 5]).isEmpty)
}

@Test func windowsInOrderStayWhenTheRestIsNotFullScreenYet() {
    #expect(FullScreenOrder.leaving([1, 2, nil]).isEmpty)
}

@Test func aWindowAheadOfItsPlaceLeavesToBeAddedAgain() {
    #expect(FullScreenOrder.leaving([2, 1]) == [1])
}

@Test func everyFullScreenWindowAfterAMissingOneLeaves() {
    #expect(FullScreenOrder.leaving([1, nil, 2, 3]) == [2, 3])
}

@Test func aWindowBehindTheFirstMissingOneLeaves() {
    #expect(FullScreenOrder.leaving([nil, 1]) == [1])
}

@Test func onlyTheWindowsFromTheFirstBreakLeave() {
    #expect(FullScreenOrder.leaving([1, 4, 2, 6]) == [2, 3])
}

@Test func twoWindowsSharingOneSpaceStayTogether() {
    #expect(FullScreenOrder.leaving([2, 2, 3]).isEmpty)
}

@Test func twoWindowsSharingOneSpaceLeaveTogether() {
    #expect(FullScreenOrder.leaving([nil, 2, 2]) == [1, 2])
}
