enum ScreenPlacement {
    static func ordered(_ indices: [Int], in screens: [VersionScreen]) -> [Int] {
        let shapes: [ScreenShape] = indices.map {
            ScreenShape(area: screens[$0].area, center: screens[$0].center)
        }
        return ScreenOrder.groups(shapes).flatMap { $0 }.map { indices[$0] }
    }

    static func widest(_ indices: [Int], in screens: [VersionScreen]) -> Int? {
        ordered(indices, in: screens).first
    }

    static func moving(
        _ removed: [Int], into kept: [Int], of screens: [VersionScreen],
        destination: (VersionScreen, [Int]) -> Int?
    ) -> [VersionScreen] {
        var moved: [Int: [ItemConfig]] = [:]
        for index in ordered(removed, in: screens) {
            guard let target = destination(screens[index], kept) else { continue }
            moved[target, default: []].append(contentsOf: screens[index].items)
        }
        return kept.map { index in
            let screen: VersionScreen = screens[index]
            return VersionScreen(
                kind: screen.kind, area: screen.area, center: screen.center, mode: screen.mode,
                anchor: screen.anchor, items: screen.items + (moved[index] ?? []))
        }
    }
}
