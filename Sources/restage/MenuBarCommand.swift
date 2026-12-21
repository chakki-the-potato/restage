import AppKit
import RestageBrand
import RestageKitDarwin

@MainActor
enum MenuBarCommand {
    private static var controller: PopoverController?

    static func run() -> Never {
        AppKitBootstrap.ensureGUIApplication()
        if let icon = AppIconRenderer.render(pixels: 512) {
            NSApplication.shared.applicationIconImage = NSImage(
                cgImage: icon, size: NSSize(width: 256, height: 256))
        }
        AppearanceSetting.apply()
        let controller = PopoverController()
        Self.controller = controller
        controller.start()
        NSApplication.shared.run()
        exit(0)
    }
}
