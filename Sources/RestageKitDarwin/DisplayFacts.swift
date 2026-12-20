import CoreGraphics
import RestageKit

public enum DisplayFacts {
    public static func active() -> [DisplayFact] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map(fact(for:))
    }

    private static func fact(for id: CGDirectDisplayID) -> DisplayFact {
        let source: CGDirectDisplayID = CGDisplayMirrorsDisplay(id)
        let mirrorSource: UInt32? =
            CGDisplayIsInMirrorSet(id) != 0 && source != kCGNullDirectDisplay ? source : nil
        return DisplayFact(
            id: id,
            isBuiltin: CGDisplayIsBuiltin(id) != 0,
            mirrorSource: mirrorSource,
            size: CGDisplayBounds(id).size)
    }
}
