import Testing

@testable import RestageKit

private func window(_ urls: [String], app: String = "Google Chrome") -> BrowserWindowTabs {
    BrowserWindowTabs(app: app, urls: urls)
}

@Test func theMostOverlappingPairIsChosenFirst() {
    let saved = [
        window(["https://a.com", "https://b.com"]),
        window(["https://a.com", "https://b.com", "https://c.com"]),
    ]
    let current = [window(["https://a.com", "https://b.com", "https://c.com?utm_source=x"])]

    let pairs = BrowserWindowPairing.pairs(saved: saved, current: current)

    #expect(pairs == [BrowserWindowPair(saved: 1, current: 0, overlap: 3)])
}

@Test func pairingIsOneToOneAndTiesGoToEarlierWindows() {
    let saved = [window(["https://a.com"]), window(["https://a.com"])]
    let current = [window(["https://a.com"]), window(["https://a.com"])]

    let pairs = BrowserWindowPairing.pairs(saved: saved, current: current)

    #expect(pairs == [
        BrowserWindowPair(saved: 0, current: 0, overlap: 1),
        BrowserWindowPair(saved: 1, current: 1, overlap: 1),
    ])
}

@Test func windowsWithoutOverlapOrOfAnotherBrowserStayUnpaired() {
    let saved = [window(["https://a.com"]), window(["https://z.com"])]
    let current = [window(["https://a.com"], app: "Safari"), window(["https://b.com"])]

    #expect(BrowserWindowPairing.pairs(saved: saved, current: current).isEmpty)
}

@Test func arrivedURLsCountAsOverlap() {
    let saved = [window(["https://example.com/a?mode=x"])]
    let current = [window(["https://example.com/a?mode=y"])]
    let arrival = ArrivedTab(
        app: "Google Chrome", saved: "https://example.com/a?mode=x",
        arrived: "https://example.com/a?mode=y", tabID: nil, session: nil)

    #expect(BrowserWindowPairing.pairs(saved: saved, current: current).isEmpty)
    #expect(BrowserWindowPairing.pairs(saved: saved, current: current, arrivals: [arrival]) == [
        BrowserWindowPair(saved: 0, current: 0, overlap: 1),
    ])
}
