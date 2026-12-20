import Foundation
import RestageKit

struct BrowserDialect {
    let applicationName: String
    let makesWindowWithURL: Bool
    let bundleID: String?
    let hasProfiles: Bool
    let canMoveTabs: Bool

    init(
        applicationName: String, makesWindowWithURL: Bool, bundleID: String? = nil,
        hasProfiles: Bool = false, canMoveTabs: Bool = false
    ) {
        self.applicationName = applicationName
        self.makesWindowWithURL = makesWindowWithURL
        self.bundleID = bundleID
        self.hasProfiles = hasProfiles
        self.canMoveTabs = canMoveTabs
    }

    private static let withoutTabControl: Set<String> = [
        "firefox", "firefox developer edition", "firefox nightly",
        "librewolf", "waterfox", "tor browser", "zen", "zen browser",
    ]

    private static let safariName = "safari"

    @MainActor
    static func forApp(_ app: AppID) throws -> BrowserDialect {
        let bundleID = try InstalledApps.bundleID(for: app)
        let name = InstalledApps.displayName(bundleID: bundleID) ?? app.rawValue
        guard InstalledApps.isBrowser(bundleID: bundleID) else {
            throw EngineError.notABrowser(name: name)
        }
        guard !withoutTabControl.contains(name.lowercased()) else {
            throw EngineError.browserWithoutTabControl(name: name)
        }
        let isSafari: Bool = name.lowercased() == safariName
        return BrowserDialect(
            applicationName: name, makesWindowWithURL: isSafari, bundleID: bundleID,
            hasProfiles: !isSafari, canMoveTabs: false)
    }

    static let tabIDSeparator: Character = "\u{1F}"

    func readWindowsScript() -> String {
        """
        set fieldSeparator to character id 9
        set lineSeparator to character id 10
        set tabIDSeparator to character id 31
        set out to ""
        tell application "\(applicationName)"
          repeat with w in windows
            try
              set out to out & (id of w)
              repeat with t in tabs of w
                set tabID to ""
                try
                  set tabID to (id of t) as string
                end try
                set out to out & fieldSeparator & tabID & tabIDSeparator & (URL of t)
              end repeat
              set out to out & lineSeparator
            end try
          end repeat
        end tell
        return out
        """
    }

    func readProfiledWindowsScript() -> String {
        """
        set fieldSeparator to character id 9
        set lineSeparator to character id 10
        set tabIDSeparator to character id 31
        set out to ""
        tell application "\(applicationName)"
          repeat with w in windows
            try
              set b to bounds of w
              set windowMode to "normal"
              try
                if (mode of w) is "incognito" then set windowMode to "private"
              end try
              set windowName to ""
              try
                set windowName to (name of w) as string
              end try
              set out to out & (id of w) & fieldSeparator & windowMode ¬
                & fieldSeparator & (item 1 of b) & fieldSeparator & (item 2 of b) ¬
                & fieldSeparator & (item 3 of b) & fieldSeparator & (item 4 of b) ¬
                & fieldSeparator & windowName
              repeat with t in tabs of w
                set tabID to ""
                try
                  set tabID to (id of t) as string
                end try
                set out to out & fieldSeparator & tabID & tabIDSeparator & (URL of t)
              end repeat
              set out to out & lineSeparator
            end try
          end repeat
        end tell
        return out
        """
    }

    func newBlankWindowScript() -> String {
        if makesWindowWithURL {
            return """
            tell application "\(applicationName)"
              make new document
            end tell
            """
        }
        return """
        tell application "\(applicationName)"
          make new window
        end tell
        """
    }

    func moveTabScript(tabNumber: Int, fromWindowID: Int, toWindowID: Int) -> String {
        """
        tell application "\(applicationName)"
          move tab \(tabNumber) of window id \(fromWindowID) to end of tabs of window id \(toWindowID)
        end tell
        """
    }

    func raiseWindowScript(windowID: Int) -> String {
        """
        tell application "\(applicationName)"
          set index of window id \(windowID) to 1
        end tell
        """
    }

    func newWindowScript(url: String) -> String {
        if makesWindowWithURL {
            return """
            tell application "\(applicationName)"
              make new document with properties {URL:"\(escape(url))"}
            end tell
            """
        }
        return """
        tell application "\(applicationName)"
          set w to make new window
          set URL of active tab of w to "\(escape(url))"
        end tell
        """
    }

    func readWindowGeometryScript() -> String {
        """
        set fieldSeparator to character id 9
        set lineSeparator to character id 10
        set out to ""
        tell application "\(applicationName)"
          repeat with w in windows
            try
              set b to bounds of w
              set windowMode to "normal"
              try
                if (mode of w) is "incognito" then set windowMode to "private"
              end try
              set out to out & (item 1 of b) & fieldSeparator & (item 2 of b) ¬
                & fieldSeparator & (item 3 of b) & fieldSeparator & (item 4 of b) ¬
                & fieldSeparator & windowMode
              repeat with t in tabs of w
                set out to out & fieldSeparator & (URL of t)
              end repeat
              set out to out & lineSeparator
            end try
          end repeat
        end tell
        return out
        """
    }

    func setFirstTabURLScript(windowID: Int, url: String) -> String {
        """
        tell application "\(applicationName)"
          tell window id \(windowID)
            set URL of tab 1 to "\(escape(url))"
          end tell
        end tell
        """
    }

    func addTabScript(windowID: Int, url: String) -> String {
        """
        tell application "\(applicationName)"
          tell window id \(windowID)
            make new tab at end of tabs with properties {URL:"\(escape(url))"}
          end tell
        end tell
        """
    }

    func frontWindowIDScript() -> String {
        """
        tell application "\(applicationName)"
          if (count of windows) is 0 then return ""
          return (id of window 1) as string
        end tell
        """
    }

    private func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
