import CoreGraphics

public enum EditorPlacement {
    private static let centeredRatio: CGFloat = 2.0 / 3.0
    private static let edgeZone: CGFloat = 1.0 / 3.0
    private static let ratioScale: Double = 10_000

    public static func unitRect(of item: ItemDraft) -> CGRect {
        switch (item.slot, item.frame) {
        case (.centered?, let ratio?):
            let width = CGFloat(ratio.width)
            let height = CGFloat(ratio.height)
            return CGRect(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height)
        case (let slot?, _):
            return unitRect(of: slot)
        case (nil, let ratio?):
            return CGRect(
                x: ratio.x, y: ratio.y, width: CGFloat(ratio.width), height: CGFloat(ratio.height))
        case (nil, nil):
            return unitRect(of: .full)
        }
    }

    public static func moved(_ item: ItemDraft, to origin: CGPoint) -> ItemDraft {
        guard !item.fullscreen else { return item }
        let current: CGRect = unitRect(of: item)
        let target = CGRect(
            x: inside(origin.x, length: current.width),
            y: inside(origin.y, length: current.height),
            width: current.width, height: current.height)
        guard rounded(target.minX) != rounded(current.minX)
                || rounded(target.minY) != rounded(current.minY) else { return item }
        var result = item
        result.slot = nil
        result.frame = RatioFrame(
            x: rounded(target.minX), y: rounded(target.minY),
            width: rounded(target.width), height: rounded(target.height))
        return result
    }

    public static func snapped(_ item: ItemDraft, at point: CGPoint) -> ItemDraft {
        guard !item.fullscreen else { return item }
        var result = item
        result.slot = cell(at: point)
        result.frame = nil
        return result
    }

    public static func cell(at point: CGPoint) -> Slot {
        let column: Int = zone(point.x)
        let row: Int = zone(point.y)
        switch (column, row) {
        case (0, 0): return .q1
        case (2, 0): return .q2
        case (0, 2): return .q3
        case (2, 2): return .q4
        case (0, _): return .leftHalf
        case (2, _): return .rightHalf
        case (_, 0): return .topHalf
        case (_, 2): return .bottomHalf
        default: return .full
        }
    }

    private static func zone(_ value: CGFloat) -> Int {
        if value < edgeZone { return 0 }
        if value > 1 - edgeZone { return 2 }
        return 1
    }

    private static func unitRect(of slot: Slot) -> CGRect {
        let third: CGFloat = 1.0 / 3.0
        switch slot {
        case .full: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .leftHalf: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .rightHalf: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .topHalf: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottomHalf: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .q1: return CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .q2: return CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .q3: return CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .q4: return CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .third1: return CGRect(x: 0, y: 0, width: third, height: 1)
        case .third2: return CGRect(x: third, y: 0, width: third, height: 1)
        case .third3: return CGRect(x: 2 * third, y: 0, width: third, height: 1)
        case .centered:
            let inset: CGFloat = (1 - centeredRatio) / 2
            return CGRect(x: inset, y: inset, width: centeredRatio, height: centeredRatio)
        }
    }

    private static func inside(_ start: CGFloat, length: CGFloat) -> CGFloat {
        guard length < 1 else { return 0 }
        return min(max(start, 0), 1 - length)
    }

    private static func rounded(_ value: CGFloat) -> Double {
        (Double(value) * ratioScale).rounded() / ratioScale
    }
}
