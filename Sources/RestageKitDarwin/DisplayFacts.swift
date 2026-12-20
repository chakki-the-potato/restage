import CoreGraphics
import RestageKit

public enum DisplayFacts {
    private typealias DisplayList = (
        UInt32, UnsafeMutablePointer<CGDirectDisplayID>?, UnsafeMutablePointer<UInt32>?
    ) -> CGError

    public static func active() -> [DisplayFact] {
        facts(from: CGGetActiveDisplayList)
    }

    public static func online() -> [DisplayFact] {
        facts(from: CGGetOnlineDisplayList)
    }

    private static func facts(from list: DisplayList) -> [DisplayFact] {
        var count: UInt32 = 0
        guard list(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard list(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map(fact(for:))
    }

    private static func fact(for id: CGDirectDisplayID) -> DisplayFact {
        let source: CGDirectDisplayID = CGDisplayMirrorsDisplay(id)
        let mirrorSource: UInt32? =
            CGDisplayIsInMirrorSet(id) != 0 && source != kCGNullDirectDisplay ? source : nil
        let serial: UInt32 = CGDisplaySerialNumber(id)
        return DisplayFact(
            id: id,
            isBuiltin: CGDisplayIsBuiltin(id) != 0,
            mirrorSource: mirrorSource,
            size: CGDisplayBounds(id).size,
            identity: DisplayIdentity(
                vendor: CGDisplayVendorNumber(id), model: CGDisplayModelNumber(id),
                serial: serial == 0 ? nil : serial))
    }
}
