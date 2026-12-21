import XCTest
@testable import Typesong

// Which copy of the app the Claude Code hook points at. Everything happens in a temporary folder.
final class HookPathTests: XCTestCase {
    private var root: URL!
    private var applications: URL { root.appendingPathComponent("Applications") }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("typesong-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func makeApp(_ path: String, extra: String? = nil) throws -> URL {
        let app = root.appendingPathComponent(path), macOS = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: macOS.appendingPathComponent("Typesong").path, contents: Data(), attributes: [.posixPermissions: 0o755])
        if let extra { try Data().write(to: app.appendingPathComponent("Contents/\(extra)")) }
        return app
    }

    private func hook(_ app: URL) -> String { "\"\(app.path)/Contents/MacOS/Typesong\" --hook" }

    func testInstalledCopyPointsAtItself() throws {
        for path in ["Applications/Typesong.app", "Applications/Music/Typesong 2.app"] {
            let app = try makeApp(path)
            XCTAssertEqual(Hook.command(for: app, in: [applications]), hook(app))
        }
    }

    func testDiskImageAndTranslocatedCopiesAreRefusedUntilInstalled() throws {
        let temporary = try ["Volumes/Typesong/Typesong.app", "AppTranslocation/0A1B/d/Typesong.app", "Applications Old/Typesong.app"].map { try makeApp($0) }
        for app in temporary { XCTAssertNil(Hook.command(for: app, in: [applications]), app.path) }

        let installed = try makeApp("Applications/Typesong.app")
        for app in temporary { XCTAssertEqual(Hook.command(for: app, in: [applications]), hook(installed), app.path) }
    }

    func testStoreEditionCannotStandIn() throws {
        let dmg = try makeApp("Volumes/Typesong/Typesong.app")
        _ = try makeApp("Applications/Typesong.app", extra: "embedded.provisionprofile")
        XCTAssertNil(Hook.command(for: dmg, in: [applications]))
    }

    func testRealApplicationsFolders() {
        XCTAssertEqual(Hook.applicationsFolders.first?.path, "/Applications")
        XCTAssertEqual(Hook.command(for: URL(fileURLWithPath: "/Applications/Typesong.app")), "\"/Applications/Typesong.app/Contents/MacOS/Typesong\" --hook")
    }

    // Someone who connected from the disk image before this fix has a dead path in their settings.
    func testConnectingAgainReplacesADeadDiskImagePath() throws {
        let settings = root.appendingPathComponent("settings.json")
        try Data(#"{"model":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo mine"}]}]}}"#.utf8).write(to: settings)
        _ = try Hook.install(command: "\"/Volumes/Typesong/Typesong.app/Contents/MacOS/Typesong\" --hook", at: settings)
        let good = hook(applications.appendingPathComponent("Typesong.app"))
        XCTAssertFalse(Hook.isInstalled(command: good, at: settings))

        _ = try Hook.install(command: good, at: settings)
        XCTAssertTrue(Hook.isInstalled(command: good, at: settings))
        let text = try String(contentsOf: settings, encoding: .utf8)
        XCTAssertFalse(text.contains("/Volumes/"))
        XCTAssertTrue(text.contains("echo mine") && text.contains(#""model" : "x""#))
    }
}
