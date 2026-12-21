enum DesktopChoice {
    static func home(of display: DisplaySpaces) -> Int {
        guard let shown = display.all.first(where: { $0.id == display.current }),
              shown.isFullScreen,
              let desktop = display.all.first(where: { !$0.isFullScreen })
        else { return display.current }
        return desktop.id
    }
}
