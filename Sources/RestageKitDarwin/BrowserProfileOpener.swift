import Foundation
import RestageKit

@MainActor
enum BrowserProfileOpener {
    private static let openTool = "/usr/bin/open"

    static func openWindow(dialect: BrowserDialect, directory: String, url: String?) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: openTool)
        process.arguments = ["-na", dialect.applicationName, "--args",
                             "--profile-directory=\(directory)", "--new-window"]
            + (url.map { [$0] } ?? [])
        let errors = Pipe()
        process.standardError = errors
        do {
            try process.run()
        } catch {
            throw EngineError.browserProfileOpenFailed(
                name: dialect.applicationName, profile: directory, reason: "\(error)")
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message: String = String(
                data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw EngineError.browserProfileOpenFailed(
                name: dialect.applicationName, profile: directory,
                reason: "\(process.terminationStatus) \(message)")
        }
    }
}
