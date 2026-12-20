import RestageKit
import Testing

@testable import restage

@Test func eachKindHasItsOwnLabel() {
    let labels: [String] = [ScreenKind.laptop, .horizontal, .vertical]
        .map { ScreenLabel.text(ScreenName(kind: $0, ordinal: nil)) }
    #expect(Set(labels).count == 3)
}

@Test func aLoneScreenOfAKindHasNoNumber() {
    let names: [ScreenName] = ScreenName.names(for: [.laptop, .horizontal, .vertical])
    #expect(names.allSatisfy { !ScreenLabel.text($0).contains("1") })
}

@Test func screensOfTheSameKindAreNumberedLeftToRight() {
    let names: [ScreenName] = ScreenName.names(for: [.laptop, .horizontal, .horizontal])
    #expect(ScreenLabel.text(names[1]).contains("1"))
    #expect(ScreenLabel.text(names[2]).contains("2"))
    #expect(ScreenLabel.text(names[1]) != ScreenLabel.text(names[2]))
}
