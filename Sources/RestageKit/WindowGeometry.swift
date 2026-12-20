import CoreGraphics

public struct WindowPosition: Sendable, Equatable {
    public let slot: Slot?
    public let frame: RatioFrame?

    public init(slot: Slot?, frame: RatioFrame?) {
        self.slot = slot
        self.frame = frame
    }
}

public enum WindowGeometry {
    public static let cellTolerance: CGFloat = 0.03
    public static let inPlaceTolerance: CGFloat = 10

    static let cellPriority: [Slot] = [
        .full, .leftHalf, .rightHalf, .topHalf, .bottomHalf,
        .q1, .q2, .q3, .q4, .third1, .third2, .third3,
    ]

    private static let ratioScale: Double = 10_000

    public static func position(of frame: CGRect, in display: DisplayInfo) -> WindowPosition {
        let area: CGRect = display.axBounds
        let tolerance = CGSize(width: area.width * cellTolerance, height: area.height * cellTolerance)

        let cell: Slot? = cellPriority.first { slot in
            let target: CGRect = SlotGeometry.frame(
                for: slot, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
            return abs(frame.minX - target.minX) <= tolerance.width
                && abs(frame.minY - target.minY) <= tolerance.height
                && abs(frame.width - target.width) <= tolerance.width
                && abs(frame.height - target.height) <= tolerance.height
        }
        if let cell { return WindowPosition(slot: cell, frame: nil) }

        let ratio: RatioFrame = self.ratio(of: frame, in: area)
        let isCentered: Bool = abs(frame.midX - area.midX) <= tolerance.width
            && abs(frame.midY - area.midY) <= tolerance.height
        return WindowPosition(slot: isCentered ? .centered : nil, frame: ratio)
    }

    public static func target(slot: Slot?, frame: RatioFrame?, in display: DisplayInfo) -> CGRect? {
        switch (slot, frame) {
        case (.centered?, let ratio?):
            return SlotGeometry.centeredFrame(
                sizedAs: ratio, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
        case (let slot?, _):
            return SlotGeometry.frame(
                for: slot, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
        case (nil, let ratio?):
            return SlotGeometry.frame(
                for: ratio, in: display.visibleFrame, primaryMaxY: display.primaryMaxY)
        case (nil, nil):
            return nil
        }
    }

    public static func screenIndex(containing frame: CGRect, in screens: [CGRect]) -> Int? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return screens.indices
            .filter { index in
                let screen: CGRect = screens[index]
                return center.x >= screen.minX && center.x <= screen.maxX
                    && center.y >= screen.minY && center.y <= screen.maxY
            }
            .min { lhs, rhs in
                if screens[lhs].minX != screens[rhs].minX {
                    return screens[lhs].minX < screens[rhs].minX
                }
                return screens[lhs].minY < screens[rhs].minY
            }
    }

    public static func isInPlace(_ frame: CGRect, _ target: CGRect) -> Bool {
        abs(frame.minX - target.minX) <= inPlaceTolerance
            && abs(frame.minY - target.minY) <= inPlaceTolerance
            && abs(frame.width - target.width) <= inPlaceTolerance
            && abs(frame.height - target.height) <= inPlaceTolerance
    }

    public static func keepingInside(_ frame: CGRect, bounds: CGRect) -> CGRect {
        CGRect(
            origin: CGPoint(
                x: inside(frame.minX, length: frame.width, from: bounds.minX, to: bounds.maxX),
                y: inside(frame.minY, length: frame.height, from: bounds.minY, to: bounds.maxY)),
            size: frame.size)
    }

    private static func inside(
        _ start: CGFloat, length: CGFloat, from lower: CGFloat, to upper: CGFloat
    ) -> CGFloat {
        guard length < upper - lower else { return lower }
        return min(max(start, lower), upper - length)
    }

    public static func ratio(of frame: CGRect, in display: DisplayInfo) -> RatioFrame {
        ratio(of: frame, in: display.axBounds)
    }

    private static func ratio(of frame: CGRect, in area: CGRect) -> RatioFrame {
        RatioFrame(
            x: rounded(Double((frame.minX - area.minX) / area.width)),
            y: rounded(Double((frame.minY - area.minY) / area.height)),
            width: rounded(Double(frame.width / area.width)),
            height: rounded(Double(frame.height / area.height)))
    }

    private static func rounded(_ value: Double) -> Double {
        (value * ratioScale).rounded() / ratioScale
    }
}
