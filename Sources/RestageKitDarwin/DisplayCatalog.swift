import AppKit
import RestageKit

@MainActor
public enum DisplayCatalog {
    private static let screenNumberKey = NSDeviceDescriptionKey("NSScreenNumber")

    public static func current() -> DisplayList? {
        AppKitBootstrap.ensureGUIApplication()
        let nsScreens: [NSScreen] = NSScreen.screens
        guard let primaryScreen = nsScreens.first else { return nil }
        let primaryMaxY: CGFloat = primaryScreen.frame.maxY

        let groups: [DisplayGroup] = DisplayConfiguration.groups(of: DisplayFacts.active())
        guard !groups.isEmpty else { return nil }

        let screens: [ActiveScreen] = groups.compactMap { group in
            guard let nsScreen = nsScreens.first(where: { screen in
                number(of: screen).map(group.memberIDs.contains) ?? false
            }) else { return nil }
            let frame: CGRect = nsScreen.frame
            return ActiveScreen(
                kind: group.kind,
                display: DisplayInfo(visibleFrame: nsScreen.visibleFrame, primaryMaxY: primaryMaxY),
                frame: CGRect(
                    x: frame.minX, y: primaryMaxY - frame.maxY,
                    width: frame.width, height: frame.height))
        }
        guard screens.count == groups.count else { return nil }
        return DisplayList(screens: screens)
    }

    private static func number(of screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[screenNumberKey] as? NSNumber)?.uint32Value
    }
}
