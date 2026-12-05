import Foundation
import GrooveCore

#if os(macOS)
func runUpgradeTest(_ argv: [String]) throws {
    let args = try Args(argv)
    guard let standardPath = args.value("standard"), let xPath = args.value("x") else {
        throw CLIError("upgrade-selftest --standard percorso/Disableton.app --x percorso/Disableton.app")
    }
    let manager = FileManager.default
    let sandbox = manager.temporaryDirectory.appendingPathComponent("Disableton upgrade test '\(UUID().uuidString)")
    try manager.createDirectory(at: sandbox, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: sandbox) }
    func check(_ condition: Bool, _ label: String) throws {
        if !condition { throw CLIError("upgrade-selftest: \(label)") }
        print("OK: \(label)")
    }
    func bundle(_ path: String, folder: String) throws -> URL {
        let url = URL(fileURLWithPath: path)
        guard url.pathExtension == "zip" else { return url }
        let extracted = sandbox.appendingPathComponent(folder)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", url.path, extracted.path]
        try process.run(); process.waitUntilExit()
        try check(process.terminationStatus == 0, "archivio \(folder) estratto")
        return extracted.appendingPathComponent("Disableton.app")
    }
    let standard = try bundle(standardPath, folder: "standard"), x = try bundle(xPath, folder: "x")
    func metadata(_ app: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        guard let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw CLIError("Info.plist non valido")
        }
        return info
    }
    func release(_ info: [String: Any], edition: AppEdition) throws -> ReleaseInfo {
        guard let version = info["CFBundleShortVersionString"] as? String else { throw CLIError("versione assente") }
        let json = try JSONSerialization.data(withJSONObject: [
            "tag_name": "v\(version)", "name": "\(edition.displayName) \(version)",
            "assets": [["name": "Disableton.zip", "browser_download_url":
                "https://github.com/MicheleLoi/Disableton/releases/download/v\(version)/Disableton.zip"]]
        ])
        guard let result = ReleaseInfo.parse(json) else { throw CLIError("release di prova non valida") }
        return result
    }
    func expectRejected(_ app: URL, _ release: ReleaseInfo, _ label: String) throws {
        var rejected = false
        do { try BundleUpgrade.validate(app, release: release, bundleIdentifier: "app.disableton.Disableton") }
        catch { rejected = true }
        try check(rejected, label)
    }
    let oldInfo = try metadata(standard), newInfo = try metadata(x)
    let oldRelease = try release(oldInfo, edition: .standard), newRelease = try release(newInfo, edition: .x)
    try BundleUpgrade.validate(standard, release: oldRelease, bundleIdentifier: "app.disableton.Disableton")
    try BundleUpgrade.validate(x, release: newRelease, bundleIdentifier: "app.disableton.Disableton")
    try check(AppEdition.fromAppMetadata(oldInfo) == .standard && AppEdition.fromAppMetadata(newInfo) == .x,
              "pacchetti standard e X firmati con metadati coerenti")
    try check(newRelease.isAvailable(after: oldRelease.version, edition: .standard), "upgrade offerto da standard a X")
    try check(!oldRelease.isAvailable(after: newRelease.version, edition: .x), "nessun ritorno automatico a standard")
    try expectRejected(standard, newRelease, "pacchetto standard respinto come aggiornamento X")

    let damaged = sandbox.appendingPathComponent("alterato.app")
    try manager.copyItem(at: x, to: damaged)
    let executable = damaged.appendingPathComponent("Contents/MacOS/Disableton")
    let handle = try FileHandle(forWritingTo: executable)
    try handle.seekToEnd(); try handle.write(contentsOf: Data("alterato".utf8)); try handle.close()
    try expectRejected(damaged, newRelease, "firma non valida respinta")

    // Both bundles and the fake user library are strictly inside this disposable directory.
    let installed = sandbox.appendingPathComponent("Applicazioni dell'utente/Disableton.app")
    try manager.createDirectory(at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
    try manager.copyItem(at: standard, to: installed)
    let library = sandbox.appendingPathComponent("Library/Application Support/Disableton/library.json")
    try manager.createDirectory(at: library.deletingLastPathComponent(), withIntermediateDirectories: true)
    let originalData = Data("{\"grooves\":[\"conservare\"],\"settings\":\"conservare\"}".utf8)
    try originalData.write(to: library)
    let work = sandbox.appendingPathComponent("download")
    try manager.createDirectory(at: work, withIntermediateDirectories: true)
    let replacement = work.appendingPathComponent("Disableton.app")
    try manager.copyItem(at: x, to: replacement)

    func install(_ replacement: URL, work: URL, failSwap: Bool = false) throws -> Int32 {
        let script = BundleUpgrade.installationScript(current: installed, replacement: replacement, work: work, reopen: false)
        let url = sandbox.appendingPathComponent("install-test.sh")
        try script.write(to: url, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [url.path]
        if failSwap {
            // Inject a failed second rename to exercise the actual rollback branch.
            let bin = sandbox.appendingPathComponent("failure-injection")
            try manager.createDirectory(at: bin, withIntermediateDirectories: true)
            let mv = bin.appendingPathComponent("mv")
            let wrapper = "#!/bin/sh\ncase \"$1\" in *'/.Disableton-new-'*) exit 1 ;; esac\nexec /bin/mv \"$@\"\n"
            try wrapper.write(to: mv, atomically: true, encoding: .utf8)
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mv.path)
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = bin.path + ":/usr/bin:/bin"
            process.environment = environment
        }
        try process.run(); process.waitUntilExit()
        return process.terminationStatus
    }
    try check(try install(replacement, work: work) == 0, "sostituzione riuscita su copia temporanea, anche con spazi e apostrofi")
    try BundleUpgrade.validate(installed, release: newRelease, bundleIdentifier: "app.disableton.Disableton")
    try check(try Data(contentsOf: library) == originalData, "libreria conservata byte per byte")
    let remainingApps = try manager.contentsOfDirectory(atPath: installed.deletingLastPathComponent().path)
    try check(remainingApps == ["Disableton.app"], "una sola app installata, nessuna copia affiancata")
    try check(try install(standard, work: work, failSwap: true) != 0, "errore di rinomina simulato")
    try BundleUpgrade.validate(installed, release: newRelease, bundleIdentifier: "app.disableton.Disableton")
    try check(try Data(contentsOf: library) == originalData, "rollback ripristina la versione precedente e conserva la libreria")
    try check(try install(sandbox.appendingPathComponent("mancante.app"), work: work) != 0,
              "copia non riuscita restituisce un errore")
    try BundleUpgrade.validate(installed, release: newRelease, bundleIdentifier: "app.disableton.Disableton")
    try check(try Data(contentsOf: library) == originalData, "app e libreria intatte dopo l'errore")
    print("Esito: OK — verifica pacchetti e sostituzione su copie temporanee; nessuna installazione reale")
}
#else
func runUpgradeTest(_ argv: [String]) throws { throw CLIError("comando disponibile solo su macOS") }
#endif
