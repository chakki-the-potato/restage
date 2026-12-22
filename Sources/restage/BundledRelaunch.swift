import Darwin
import Foundation

enum BundledRelaunch {
    static func runIfLinked() {
        guard let executable: URL = Bundle.main.executableURL,
              let target: String = bundledPath(of: executable) else { return }
        var arguments: [UnsafeMutablePointer<CChar>?] =
            ([target] + CommandLine.arguments.dropFirst()).map { strdup($0) }
        arguments.append(nil)
        execv(target, arguments)
        perror(target)
        exit(1)
    }

    static func bundledPath(of executable: URL) -> String? {
        let resolved: String = executable.resolvingSymlinksInPath().path
        guard resolved != executable.path, resolved.contains(".app/Contents/MacOS/") else {
            return nil
        }
        return resolved
    }
}
