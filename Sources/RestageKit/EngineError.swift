public enum EngineError: Error, CustomStringConvertible {
    case accessibilityNotTrusted
    case appNotFound(name: String, suggestions: [String])
    case ambiguousApp(name: String, candidates: [String])
    case applicationNotFound(bundleID: String)
    case launchFailed(bundleID: String, underlying: String)
    case openPathMissing(path: String)
    case openPathFailed(path: String, underlying: String)
    case windowTimeout(pid: Int32, seconds: Double)
    case windowOnOtherSpace(pid: Int32, windowCount: Int)
    case windowOffDisplay(pid: Int32, windowCount: Int)
    case noWindowMatchingTitle(pid: Int32, wanted: String, available: [String])
    case windowsExhausted(pid: Int32, have: Int)
    case axDisabled
    case browserWithoutTabControl(name: String)
    case notABrowser(name: String)
    case browserProfileMissing(name: String, profile: String)
    case browserProfilesUnreadable(name: String, reason: String)
    case browserProfileOpenFailed(name: String, profile: String, reason: String)

    public var description: String {
        switch self {
        case .accessibilityNotTrusted:
            return L10n.string("error.engine.accessibility_not_trusted")
        case .appNotFound(let name, let suggestions):
            let hint = suggestions.isEmpty
                ? ""
                : L10n.string(
                    "error.engine.app_not_found.suggestion",
                    suggestions.joined(separator: ", "))
            return L10n.string("error.engine.app_not_found", name) + hint
        case .ambiguousApp(let name, let candidates):
            return L10n.string(
                "error.engine.ambiguous_app", name, candidates.joined(separator: ", "))
        case .applicationNotFound(let bundleID):
            return L10n.string("error.engine.application_not_found", bundleID)
        case .launchFailed(let bundleID, let underlying):
            return L10n.string("error.engine.launch_failed", bundleID, underlying)
        case .openPathMissing(let path):
            return L10n.string("error.engine.open_path_missing", path)
        case .openPathFailed(let path, let underlying):
            return L10n.string("error.engine.open_path_failed", path, underlying)
        case .windowTimeout(let pid, let seconds):
            return L10n.string("error.engine.window_timeout", seconds)
        case .noWindowMatchingTitle(_, let wanted, let available):
            let titles = available.isEmpty
                ? L10n.string("error.engine.no_windows_open")
                : L10n.string("error.engine.windows_open", available.joined(separator: ", "))
            return L10n.string("error.engine.no_window_matching_title", wanted, titles)
        case .windowOnOtherSpace(let pid, let count):
            return L10n.string("error.engine.window_on_other_space", count)
        case .windowOffDisplay(_, let count):
            return L10n.string("error.engine.window_off_display", count)
        case .windowsExhausted(_, let have):
            return L10n.string("error.engine.windows_exhausted", have)
        case .axDisabled:
            return L10n.string("error.engine.ax_disabled")
        case .browserWithoutTabControl(let name):
            return L10n.string("error.engine.browser_without_tab_control", name)
        case .notABrowser(let name):
            return L10n.string("error.engine.not_a_browser", name)
        case .browserProfileMissing(let name, let profile):
            return L10n.string("error.engine.browser_profile_missing", profile, name)
        case .browserProfilesUnreadable(let name, let reason):
            return L10n.string("error.engine.browser_profiles_unreadable", name, reason)
        case .browserProfileOpenFailed(let name, let profile, let reason):
            return L10n.string("error.engine.browser_profile_open_failed", profile, name, reason)
        }
    }
}
