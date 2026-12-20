import CoreGraphics

public enum SlotGeometry {
    private static let centeredRatio: CGFloat = 2.0 / 3.0

    public static func frame(for slot: Slot, in visibleFrame: CGRect, primaryMaxY: CGFloat) -> CGRect {
        toAX(cocoaFrame(for: slot, in: visibleFrame), primaryMaxY: primaryMaxY)
    }

    public static func frame(
        for ratio: RatioFrame, in visibleFrame: CGRect, primaryMaxY: CGFloat
    ) -> CGRect {
        let area = toAX(inscribedIntegral(visibleFrame), primaryMaxY: primaryMaxY)
        return CGRect(
            x: (area.minX + CGFloat(ratio.x) * area.width).rounded(),
            y: (area.minY + CGFloat(ratio.y) * area.height).rounded(),
            width: (CGFloat(ratio.width) * area.width).rounded(),
            height: (CGFloat(ratio.height) * area.height).rounded())
    }

    public static func centeredFrame(
        sizedAs ratio: RatioFrame, in visibleFrame: CGRect, primaryMaxY: CGFloat
    ) -> CGRect {
        let vf = inscribedIntegral(visibleFrame)
        return toAX(
            centered(
                width: (CGFloat(ratio.width) * vf.width).rounded(),
                height: (CGFloat(ratio.height) * vf.height).rounded(), in: vf),
            primaryMaxY: primaryMaxY)
    }

    private static func cocoaFrame(for slot: Slot, in visibleFrame: CGRect) -> CGRect {
        let vf = inscribedIntegral(visibleFrame)
        let leftWidth = (vf.width / 2).rounded(.up)
        let rightWidth = vf.width - leftWidth
        let topHeight = (vf.height / 2).rounded(.up)
        let bottomHeight = vf.height - topHeight
        let topY = vf.maxY - topHeight
        let firstThirdX = vf.minX + (vf.width / 3).rounded()
        let secondThirdX = vf.minX + (vf.width * 2 / 3).rounded()

        switch slot {
        case .full:
            return vf
        case .leftHalf:
            return CGRect(x: vf.minX, y: vf.minY, width: leftWidth, height: vf.height)
        case .rightHalf:
            return CGRect(x: vf.minX + leftWidth, y: vf.minY, width: rightWidth, height: vf.height)
        case .topHalf:
            return CGRect(x: vf.minX, y: topY, width: vf.width, height: topHeight)
        case .bottomHalf:
            return CGRect(x: vf.minX, y: vf.minY, width: vf.width, height: bottomHeight)
        case .q1:
            return CGRect(x: vf.minX, y: topY, width: leftWidth, height: topHeight)
        case .q2:
            return CGRect(x: vf.minX + leftWidth, y: topY, width: rightWidth, height: topHeight)
        case .q3:
            return CGRect(x: vf.minX, y: vf.minY, width: leftWidth, height: bottomHeight)
        case .q4:
            return CGRect(x: vf.minX + leftWidth, y: vf.minY, width: rightWidth, height: bottomHeight)
        case .third1:
            return CGRect(x: vf.minX, y: vf.minY, width: firstThirdX - vf.minX, height: vf.height)
        case .third2:
            return CGRect(
                x: firstThirdX, y: vf.minY, width: secondThirdX - firstThirdX, height: vf.height)
        case .third3:
            return CGRect(x: secondThirdX, y: vf.minY, width: vf.maxX - secondThirdX, height: vf.height)
        case .centered:
            return centered(
                width: (vf.width * centeredRatio).rounded(),
                height: (vf.height * centeredRatio).rounded(), in: vf)
        }
    }

    private static func centered(width: CGFloat, height: CGFloat, in vf: CGRect) -> CGRect {
        CGRect(
            x: vf.minX + ((vf.width - width) / 2).rounded(),
            y: vf.minY + ((vf.height - height) / 2).rounded(),
            width: width,
            height: height)
    }

    private static func toAX(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryMaxY - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func inscribedIntegral(_ rect: CGRect) -> CGRect {
        let minX = rect.minX.rounded(.up)
        let minY = rect.minY.rounded(.up)
        let maxX = rect.maxX.rounded(.down)
        let maxY = rect.maxY.rounded(.down)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
