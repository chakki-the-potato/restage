import AppKit
import RestageKit

@MainActor
public enum RunningAppOwner {
    public static func owner(of app: NSRunningApplication) -> InstalledApp? {
        guard app.activationPolicy == .regular, let path = app.bundleURL?.path else { return nil }
        return InstalledApps.owner(ofBundlePath: path)
    }

    public static func bundleID(of app: NSRunningApplication) -> String? {
        owner(of: app)?.bundleID ?? app.bundleIdentifier
    }

    public static func identity(of app: NSRunningApplication) -> (name: String, bundleID: String)? {
        if let owner = owner(of: app) { return (owner.name, owner.bundleID) }
        guard let bundleID = app.bundleIdentifier else { return nil }
        let name: String = InstalledApps.displayName(bundleID: bundleID)
            ?? app.localizedName ?? bundleID
        return (name, bundleID)
    }
}
