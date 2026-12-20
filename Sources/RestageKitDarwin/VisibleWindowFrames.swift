import CoreGraphics
import Foundation

public enum VisibleWindowFrames {
    public static func current() -> [Int: CGRect] {
        let list: [[String: Any]] = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.reduce(into: [:]) { result, window in
            guard window[kCGWindowLayer as String] as? Int == 0,
                  let number = window[kCGWindowNumber as String] as? Int,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return }
            result[number] = frame
        }
    }
}
