import CoreGraphics

public struct DisplayFact: Sendable, Equatable {
    public let id: UInt32
    public let isBuiltin: Bool
    public let mirrorSource: UInt32?
    public let size: CGSize

    public init(id: UInt32, isBuiltin: Bool, mirrorSource: UInt32?, size: CGSize) {
        self.id = id
        self.isBuiltin = isBuiltin
        self.mirrorSource = mirrorSource
        self.size = size
    }
}

public struct DisplayGroup: Sendable, Equatable {
    public let kind: ScreenKind
    public let memberIDs: [UInt32]

    public init(kind: ScreenKind, memberIDs: [UInt32]) {
        self.kind = kind
        self.memberIDs = memberIDs
    }
}

public struct DisplayConfiguration: Hashable, Sendable, CustomStringConvertible {
    private static let separator: Character = "+"

    public let kinds: [ScreenKind]

    public init(kinds: [ScreenKind]) {
        self.kinds = kinds.sorted()
    }

    public init?(key: String) {
        let kinds: [ScreenKind] = key
            .split(separator: Self.separator, omittingEmptySubsequences: false)
            .compactMap { ScreenKind(rawValue: String($0)) }
        guard !kinds.isEmpty else { return nil }
        self.init(kinds: kinds)
        guard self.key == key else { return nil }
    }

    public init(facts: [DisplayFact]) {
        self.init(kinds: Self.groups(of: facts).map(\.kind))
    }

    public var key: String { kinds.map(\.rawValue).joined(separator: String(Self.separator)) }

    public var description: String { key }

    public static func kind(isBuiltin: Bool, size: CGSize) -> ScreenKind {
        if isBuiltin { return .laptop }
        return size.height > size.width ? .vertical : .horizontal
    }

    public static func groups(of facts: [DisplayFact]) -> [DisplayGroup] {
        let roots: [UInt32] = facts.map { $0.mirrorSource ?? $0.id }
        let orderedRoots: [UInt32] = roots.enumerated()
            .filter { position, root in !roots.prefix(position).contains(root) }
            .map(\.element)
        return orderedRoots.map { root in
            let members: [DisplayFact] = facts.filter { ($0.mirrorSource ?? $0.id) == root }
            let source: DisplayFact = members.first { $0.id == root } ?? members[0]
            let kind: ScreenKind = members.contains(where: \.isBuiltin)
                ? .laptop : Self.kind(isBuiltin: false, size: source.size)
            return DisplayGroup(kind: kind, memberIDs: members.map(\.id))
        }
    }
}
