import Foundation

public enum AppOwnership {
    public static func owner(ofBundlePath path: String, installedPaths: [String]) -> String? {
        let target: [String] = components(of: path)
        return installedPaths
            .map { (path: $0, components: components(of: $0)) }
            .filter { candidate in
                candidate.components.count < target.count
                    && Array(target.prefix(candidate.components.count)) == candidate.components
            }
            .min { $0.components.count < $1.components.count }?
            .path
    }

    private static func components(of path: String) -> [String] {
        URL(fileURLWithPath: path).standardizedFileURL.pathComponents
            .filter { $0 != "/" }
    }
}
