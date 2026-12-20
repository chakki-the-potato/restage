import Testing

@testable import RestageKit

private func same(_ saved: String, _ current: String) -> Bool {
    TabIdentity.isSame(saved: saved, current: current)
}

@Test func wwwCaseAndSchemeDoNotMatter() {
    #expect(same("https://www.Example.com/a", "http://example.COM/a"))
    #expect(!same("https://example.com/a", "https://example.org/a"))
}

@Test func portsEightyAndFourFortyThreeAreTheSame() {
    #expect(same("https://example.com/a", "https://example.com:443/a"))
    #expect(same("http://example.com:80/a", "https://example.com:443/a"))
    #expect(!same("https://example.com/a", "https://example.com:8080/a"))
}

@Test func aTrailingSlashIsIgnoredButPathCaseCounts() {
    #expect(same("https://example.com/a/", "https://example.com/a"))
    #expect(same("https://example.com/", "https://example.com"))
    #expect(!same("https://example.com/A", "https://example.com/a"))
}

@Test func percentEncodingIsDecodedInPathsAndQueries() {
    #expect(same("https://example.com/a%20b", "https://example.com/a b"))
    #expect(same("https://example.com/%7Euser", "https://example.com/~user"))
    #expect(same("https://example.com/s?q=a+b", "https://example.com/s?q=a%20b"))
}

@Test func theOpenTabMayCarryExtraQueryNamesButNotFewer() {
    #expect(same("https://example.com/s?q=1", "https://example.com/s?q=1&page=2"))
    #expect(same("https://example.com/s?a=1&b=2", "https://example.com/s?b=2&a=1"))
    #expect(!same("https://example.com/s?q=1&page=2", "https://example.com/s?q=1"))
    #expect(!same("https://example.com/s?q=1", "https://example.com/s?q=2"))
    #expect(!same("https://example.com/s?Q=1", "https://example.com/s?q=1"))
}

@Test func repeatedNamesCompareAsSetsAndBareNamesAreEmpty() {
    #expect(same("https://example.com/s?a=1&a=2", "https://example.com/s?a=2&a=1&a=1"))
    #expect(!same("https://example.com/s?a=1&a=2", "https://example.com/s?a=1"))
    #expect(same("https://example.com/s?flag", "https://example.com/s?flag="))
}

@Test func trackingNamesAreIgnored() {
    #expect(same("https://example.com/a", "https://example.com/a?utm_source=x&UTM_Medium=y"))
    #expect(same("https://example.com/a?utm_source=x", "https://example.com/a"))
    #expect(same("https://example.com/a", "https://example.com/a?fbclid=1&gclid=2&usp=s&si=3"))
}

@Test func youTubeTimeIsIgnoredOnlyOnYouTube() {
    #expect(same("https://www.youtube.com/watch?v=abc", "https://youtube.com/watch?v=abc&t=42"))
    #expect(same("https://youtu.be/abc?t=10", "https://youtu.be/abc"))
    #expect(!same("https://www.youtube.com/watch?v=abc", "https://youtube.com/watch?v=xyz"))
    #expect(!same("https://example.com/a?t=1", "https://example.com/a?t=2"))
}

@Test func plainFragmentsAreIgnoredButHashRoutesCount() {
    #expect(same("https://example.com/a#top", "https://example.com/a#bottom"))
    #expect(same("https://app.com/#/inbox/", "https://app.com/#/inbox"))
    #expect(!same("https://app.com/#/inbox", "https://app.com/#/sent"))
    #expect(!same("https://app.com/#!/inbox", "https://app.com/"))
    #expect(same("https://app.com/#/", "https://app.com/"))
    #expect(!same("https://app.com/#/Inbox", "https://app.com/#/inbox"))
}

@Test func anArrivedURLOnTheSamePathMatchesAnyTab() {
    let lookup = TabLookup(app: "Google Chrome", arrivals: [ArrivedTab(
        app: "Google Chrome", saved: "https://example.com/a", arrived: "https://example.com/a?lang=en",
        tabID: nil, session: nil)])

    #expect(TabIdentity.matches(
        saved: "https://example.com/a?lang=en", tab: OpenTab(url: "https://example.com/a?lang=en"),
        lookup: TabLookup(app: "Google Chrome")))
    #expect(!TabIdentity.matches(
        saved: "https://example.com/a?mode=x", tab: OpenTab(url: "https://example.com/a?lang=en"),
        lookup: lookup))
    let redirected = ArrivedTab(
        app: "Google Chrome", saved: "https://example.com/a?mode=x",
        arrived: "https://example.com/a?mode=y", tabID: nil, session: nil)
    #expect(TabIdentity.matches(
        saved: "https://example.com/a?mode=x", tab: OpenTab(url: "https://example.com/a?mode=y"),
        lookup: TabLookup(app: "Google Chrome", arrivals: [redirected])))
    #expect(!TabIdentity.matches(
        saved: "https://example.com/a?mode=x", tab: OpenTab(url: "https://example.com/a?mode=y"),
        lookup: TabLookup(app: "Safari", arrivals: [redirected])))
}

@Test func anArrivedURLOnAnotherPathMatchesOnlyTheTabRestageOpened() {
    let record = ArrivedTab(
        app: "Google Chrome", saved: "https://example.com/login", arrived: "https://example.com/home",
        tabID: "7", session: "s1")
    let lookup = TabLookup(app: "Google Chrome", session: "s1", arrivals: [record])

    #expect(TabIdentity.matches(
        saved: "https://example.com/login", tab: OpenTab(url: "https://example.com/home", id: "7"),
        lookup: lookup))
    #expect(!TabIdentity.matches(
        saved: "https://example.com/login", tab: OpenTab(url: "https://example.com/home", id: "8"),
        lookup: lookup))
    #expect(!TabIdentity.matches(
        saved: "https://example.com/login", tab: OpenTab(url: "https://example.com/home", id: "7"),
        lookup: TabLookup(app: "Google Chrome", session: "s2", arrivals: [record])))
    #expect(TabIdentity.matches(
        saved: "https://example.com/login", tab: OpenTab(url: "https://example.com/login", id: "9"),
        lookup: TabLookup(app: "Google Chrome", session: "s2", arrivals: [record])))
}
