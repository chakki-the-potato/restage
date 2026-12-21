public enum FullScreenOrder {
    public static func leaving(_ positions: [Int?]) -> [Int] {
        var last: Int = -1
        var kept: Int = 0
        for position in positions {
            guard let position, position >= last else { break }
            last = position
            kept += 1
        }
        return positions.indices.filter { $0 >= kept && positions[$0] != nil }
    }
}
