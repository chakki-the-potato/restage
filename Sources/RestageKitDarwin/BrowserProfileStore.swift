import AppKit
import RestageKit

enum BrowserProfileList {
    case known([BrowserProfile])
    case unavailable(reason: String)
}

@MainActor
enum BrowserProfileStore {
    private static let productDirectoryKey = "CrProductDirName"
    private static let localStateFile = "Local State"

    private static let dataDirectories: [String: String] = [
        "com.google.Chrome": "Google/Chrome",
        "com.google.Chrome.beta": "Google/Chrome Beta",
        "com.google.Chrome.dev": "Google/Chrome Dev",
        "com.google.Chrome.canary": "Google/Chrome Canary",
        "org.chromium.Chromium": "Chromium",
        "com.brave.Browser": "BraveSoftware/Brave-Browser",
        "com.microsoft.edgemac": "Microsoft Edge",
        "com.vivaldi.Vivaldi": "Vivaldi",
        "company.thebrowser.Browser": "Arc/User Data",
        "at.studio.AsideBrowser": "Aside",
    ]

    static func read(_ dialect: BrowserDialect) -> BrowserProfileList {
        guard let bundleID = dialect.bundleID, let folder = dataDirectory(bundleID: bundleID) else {
            return .unavailable(reason: L10n.string("error.profiles.no_data_folder"))
        }
        let file: URL = folder.appendingPathComponent(localStateFile)
        do {
            let data: Data = try Data(contentsOf: file)
            return .known(try BrowserProfiles.parseLocalState(data))
        } catch {
            return .unavailable(reason: "\(file.path): \(error)")
        }
    }

    private static func dataDirectory(bundleID: String) -> URL? {
        let relative: String? = productDirectory(bundleID: bundleID) ?? dataDirectories[bundleID]
        guard let relative,
              let support = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return support.appendingPathComponent(relative, isDirectory: true)
    }

    private static func productDirectory(bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return Bundle(url: url)?.object(forInfoDictionaryKey: productDirectoryKey) as? String
    }
}
