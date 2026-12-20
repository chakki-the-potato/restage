public enum Slot: String, CaseIterable, Sendable {
    case full
    case leftHalf = "left-half"
    case rightHalf = "right-half"
    case topHalf = "top-half"
    case bottomHalf = "bottom-half"
    case q1
    case q2
    case q3
    case q4
    case centered = "center"
}
