import Foundation

/// Shared by the real updater and the macOS upgrade test on disposable bundle copies.
public enum BundleUpgrade {
    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    public static func validate(_ app: URL, release: ReleaseInfo, bundleIdentifier: String) throws {
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              release.matchesAppMetadata(info, bundleIdentifier: bundleIdentifier) else {
            throw Failure(description: "Il file scaricato non è la versione attesa di \(release.edition.displayName)")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--verify", "--deep", "--strict", app.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure(description: "La firma dell'app scaricata non è valida")
        }
    }

    /// Stage on the installation volume, then rename. A failed copy leaves the old app intact.
    /// The script never accesses the user's Application Support directory.
    public static func installationScript(current: URL, replacement: URL, work: URL,
                                          parentPID: Int32? = nil, reopen: Bool = true) -> String {
        func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let token = UUID().uuidString
        let staged = current.deletingLastPathComponent().appendingPathComponent(".Disableton-new-\(token).app")
        let backup = current.deletingLastPathComponent().appendingPathComponent(".Disableton-old-\(token).app")
        let wait = parentPID.map { "while kill -0 \($0) 2>/dev/null; do sleep 0.2; done" } ?? ":"
        let open = reopen ? "/usr/bin/open \(quote(current.path))" : ":"
        return """
        #!/bin/sh
        set -eu
        \(wait)
        if ! /usr/bin/ditto \(quote(replacement.path)) \(quote(staged.path)); then
          rm -rf \(quote(staged.path))
          exit 1
        fi
        if ! mv \(quote(current.path)) \(quote(backup.path)); then
          rm -rf \(quote(staged.path))
          exit 1
        fi
        if ! mv \(quote(staged.path)) \(quote(current.path)); then
          mv \(quote(backup.path)) \(quote(current.path))
          rm -rf \(quote(staged.path))
          exit 1
        fi
        rm -rf \(quote(backup.path))
        /usr/bin/xattr -dr com.apple.quarantine \(quote(current.path)) 2>/dev/null || true
        \(open)
        rm -rf \(quote(work.path))
        """
    }
}
