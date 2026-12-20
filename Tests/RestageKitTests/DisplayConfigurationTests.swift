import CoreGraphics
import Testing

@testable import RestageKit

private func fact(
    _ id: UInt32, builtin: Bool = false, mirrors source: UInt32? = nil,
    _ width: CGFloat, _ height: CGFloat
) -> DisplayFact {
    DisplayFact(
        id: id, isBuiltin: builtin, mirrorSource: source,
        size: CGSize(width: width, height: height))
}

@Test func aSquareScreenCountsAsHorizontal() {
    #expect(DisplayConfiguration.kind(isBuiltin: false, size: CGSize(width: 1920, height: 1920))
        == .horizontal)
}

@Test func orientationComesFromWidthAndHeight() {
    #expect(DisplayConfiguration.kind(isBuiltin: false, size: CGSize(width: 2560, height: 1440))
        == .horizontal)
    #expect(DisplayConfiguration.kind(isBuiltin: false, size: CGSize(width: 1080, height: 1920))
        == .vertical)
}

@Test func theBuiltInPanelIsLWhateverItsShape() {
    #expect(DisplayConfiguration.kind(isBuiltin: true, size: CGSize(width: 982, height: 1512))
        == .laptop)
}

@Test func aClosedLidLeavesOnlyTheExternalScreens() {
    let open = DisplayConfiguration(facts: [
        fact(1, builtin: true, 1512, 982), fact(2, 3008, 1692), fact(3, 1080, 1920),
    ])
    let closed = DisplayConfiguration(facts: [fact(2, 3008, 1692), fact(3, 1080, 1920)])
    #expect(open.description == "L+H+V")
    #expect(closed.description == "H+V")
    #expect(!closed.kinds.contains(.laptop))
}

@Test func theLaptopAloneDiffersFromOneExternalScreen() {
    let laptop = DisplayConfiguration(facts: [fact(1, builtin: true, 1512, 982)])
    let horizontal = DisplayConfiguration(facts: [fact(2, 2560, 1440)])
    #expect(laptop != horizontal)
    #expect(laptop.description == "L")
    #expect(horizontal.description == "H")
}

@Test func theOrderOfScreensDoesNotChangeTheConfiguration() {
    let left = DisplayConfiguration(facts: [fact(3, 1080, 1920), fact(1, builtin: true, 1512, 982)])
    let right = DisplayConfiguration(facts: [fact(1, builtin: true, 1512, 982), fact(3, 1080, 1920)])
    #expect(left == right)
    #expect(left.description == "L+V")
}

@Test func aMirrorSetCountsOnce() {
    let configuration = DisplayConfiguration(facts: [
        fact(2, 2560, 1440), fact(3, mirrors: 2, 1920, 1080),
    ])
    #expect(configuration.description == "H")
}

@Test func aMirrorSetWithTheLaptopCountsAsL() {
    let groups = DisplayConfiguration.groups(of: [
        fact(1, builtin: true, 1512, 982), fact(2, mirrors: 1, 1080, 1920),
    ])
    #expect(groups == [DisplayGroup(kind: .laptop, memberIDs: [1, 2])])
}

@Test func aMirrorSetTakesTheOrientationOfItsSource() {
    let groups = DisplayConfiguration.groups(of: [
        fact(4, mirrors: 3, 1920, 1080), fact(3, 1080, 1920),
    ])
    #expect(groups == [DisplayGroup(kind: .vertical, memberIDs: [4, 3])])
}

@Test func theKeyParsesOnlyInCanonicalOrder() {
    #expect(DisplayConfiguration(key: "L+H+V")?.kinds == [.laptop, .horizontal, .vertical])
    #expect(DisplayConfiguration(key: "H+H")?.kinds == [.horizontal, .horizontal])
    #expect(DisplayConfiguration(key: "H+L") == nil)
    #expect(DisplayConfiguration(key: "L+X") == nil)
    #expect(DisplayConfiguration(key: "") == nil)
    #expect(DisplayConfiguration(key: "L+") == nil)
}
