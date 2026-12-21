import CoreGraphics

public enum AppIconRenderer {
    private static let simplifiedThreshold = 40

    private static let plateInsetRatio: CGFloat = 100.0 / 1024.0
    private static let plateCornerRatio: CGFloat = 0.2247

    private static let topColor = CGColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1)
    private static let bottomColor = CGColor(srgbRed: 0.925, green: 0.925, blue: 0.935, alpha: 1)
    private static let markTopColor = CGColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1)
    private static let markBottomColor = CGColor(srgbRed: 0.08, green: 0.08, blue: 0.09, alpha: 1)

    private static let rimAlpha: CGFloat = 0.08
    private static let topHighlightAlpha: CGFloat = 0.9
    private static let markShadowAlpha: CGFloat = 0.10

    public static func render(pixels: Int) -> CGImage? {
        let side = CGFloat(pixels)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    | CGBitmapInfo.byteOrder32Big.rawValue)
        else { return nil }

        context.setShouldAntialias(true)
        context.interpolationQuality = .high

        let plate = drawPlate(in: context, side: side, colorSpace: colorSpace)
        drawMark(
            in: context, plate: plate, side: side, colorSpace: colorSpace,
            simplified: pixels <= simplifiedThreshold)

        return context.makeImage()
    }

    private static func drawPlate(
        in context: CGContext, side: CGFloat, colorSpace: CGColorSpace
    ) -> CGRect {
        let inset = side * plateInsetRatio
        let plate = CGRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
        let radius = plate.width * plateCornerRatio
        let path = CGPath(
            roundedRect: plate, cornerWidth: radius, cornerHeight: radius, transform: nil)

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -side * 0.012), blur: side * 0.024,
            color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.26))
        context.setFillColor(bottomColor)
        context.addPath(path)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(path)
        context.clip()
        if let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [topColor, bottomColor] as CFArray, locations: [0, 1]
        ) {
            context.drawLinearGradient(
                gradient, start: CGPoint(x: plate.midX, y: plate.maxY),
                end: CGPoint(x: plate.midX, y: plate.minY), options: [])
        }
        let highlightWidth = max(side * 0.004, 1)
        let innerRect = plate.insetBy(dx: highlightWidth / 2, dy: highlightWidth / 2)
        let innerPath = CGPath(
            roundedRect: innerRect,
            cornerWidth: max(radius - highlightWidth / 2, 0),
            cornerHeight: max(radius - highlightWidth / 2, 0),
            transform: nil)
        context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: topHighlightAlpha))
        context.setLineWidth(highlightWidth)
        context.addPath(innerPath)
        context.strokePath()
        context.restoreGState()

        let rimWidth = max(side * 0.0025, 0.75)
        let rimRect = plate.insetBy(dx: rimWidth / 2, dy: rimWidth / 2)
        let rimPath = CGPath(
            roundedRect: rimRect,
            cornerWidth: max(radius - rimWidth / 2, 0),
            cornerHeight: max(radius - rimWidth / 2, 0),
            transform: nil)
        context.saveGState()
        context.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: rimAlpha))
        context.setLineWidth(rimWidth)
        context.addPath(rimPath)
        context.strokePath()
        context.restoreGState()

        return plate
    }

    private static func drawMark(
        in context: CGContext, plate: CGRect, side: CGFloat, colorSpace: CGColorSpace,
        simplified: Bool
    ) {
        let insetRatio: CGFloat = simplified ? 0.19 : 0.215
        let mark = plate.insetBy(dx: plate.width * insetRatio, dy: plate.height * insetRatio)
        let slots = BrandMark.slots(
            in: mark,
            cornerRatio: simplified ? 0.06 : 0.095,
            gapRatio: simplified ? BrandMark.expandedGapRatio : BrandMark.defaultGapRatio)

        if simplified {
            let markSide: CGFloat = side <= 20 ? 8 : round(plate.width * 0.62)
            let gap: CGFloat = 2
            let adjustedSide = Int(markSide) % 2 == 0 ? markSide : markSide + 1
            let origin = floor((side - adjustedSide) / 2)
            let col = (adjustedSide - gap) / 2
            let radius: CGFloat = side <= 20 ? 0.5 : 1.5
            let rects = [
                CGRect(x: origin, y: origin, width: col, height: adjustedSide),
                CGRect(x: origin + col + gap, y: origin + col + gap, width: col, height: col),
                CGRect(x: origin + col + gap, y: origin, width: col, height: col),
            ]
            context.setFillColor(markBottomColor)
            context.addPath(BrandMark.path(rects, cornerRadius: radius))
            context.fillPath()
            return
        }

        let markGradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [markTopColor, markBottomColor] as CFArray, locations: [0, 1])

        let primaryPath = BrandMark.path([slots.primary], cornerRadius: slots.cornerRadius)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -side * 0.006), blur: side * 0.014,
            color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: markShadowAlpha))
        context.setFillColor(markBottomColor)
        context.addPath(primaryPath)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(primaryPath)
        context.clip()
        if let markGradient {
            context.drawLinearGradient(
                markGradient, start: CGPoint(x: slots.primary.midX, y: slots.primary.maxY),
                end: CGPoint(x: slots.primary.midX, y: slots.primary.minY), options: [])
        }
        let sheenWidth = max(side * 0.0025, 1)
        let sheenPath = BrandMark.path(
            [slots.primary], cornerRadius: slots.cornerRadius, inset: sheenWidth / 2)
        context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
        context.setLineWidth(sheenWidth)
        context.addPath(sheenPath)
        context.strokePath()
        context.restoreGState()

        let lineWidth = mark.width * 0.08
        let secondaryPath = BrandMark.path(
            slots.secondary, cornerRadius: slots.cornerRadius, inset: lineWidth / 2)

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -side * 0.004), blur: side * 0.009,
            color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: markShadowAlpha * 0.6))
        context.setStrokeColor(markBottomColor)
        context.setLineWidth(lineWidth)
        context.addPath(secondaryPath)
        context.strokePath()
        context.restoreGState()

        let stroked = secondaryPath.copy(
            strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10)
        context.saveGState()
        context.addPath(stroked)
        context.clip()
        if let markGradient {
            context.drawLinearGradient(
                markGradient, start: CGPoint(x: mark.midX, y: mark.maxY),
                end: CGPoint(x: mark.midX, y: mark.minY), options: [])
        }
        context.restoreGState()
    }
}
