import Foundation

public enum WorkspaceNameLine {
    private static let key = "workspace:"

    public static func apply(_ name: String, to yaml: String) -> String {
        var lines = yaml.components(separatedBy: "\n")
        let line = "\(key) \(ConfigWriter.scalar(name))"

        if let index = lines.firstIndex(where: { $0.hasPrefix(key) }) {
            lines[index] = line
        } else {
            lines.insert(line, at: 0)
        }
        return lines.joined(separator: "\n")
    }
}
