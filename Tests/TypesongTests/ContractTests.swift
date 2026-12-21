import Foundation
import XCTest
@testable import Typesong

// Runs the shared cases in Tests/contract against the Mac host. The Windows/Linux host runs the same files
// (desktop/src-tauri/src/contract.rs), so a change that breaks either side's agreement fails here or there.
final class ContractTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("contract")

    private func load(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.folder.appendingPathComponent(name))
        let json = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        return try XCTUnwrap(expand(json) as? [String: Any], "\(name) isn't a JSON object")
    }

    // {"$repeat": s, "times": n} is s n times; {"$list": x, "times": n} is n copies of x.
    private func expand(_ v: Any) -> Any {
        if let d = v as? [String: Any] {
            if let s = d["$repeat"] as? String, let n = d["times"] as? Int, d.count == 2 {
                return String(repeating: s, count: n)
            }
            if let item = d["$list"], let n = d["times"] as? Int, d.count == 2 {
                return Array(repeating: expand(item), count: n)
            }
            return d.mapValues(expand)
        }
        if let a = v as? [Any] { return a.map(expand) }
        return v
    }

    private func same(_ got: [[String: Any]], _ want: Any?, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue((got as NSArray).isEqual(want as? NSArray ?? []), "\(name): got \(got), want \(want ?? "[]")", file: file, line: line)
    }

    // MARK: agent door

    func testAgentDoorRequests() throws {
        let cases = try XCTUnwrap(load("agent-door.json")["requests"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for c in cases {
            let name = c["name"] as? String ?? "?"
            let request: String
            if let parts = c["request"] as? [String] { request = parts.joined() } else { request = c["request"] as? String ?? "" }
            let want = c["status"] as? String ?? ""
            switch AgentServer.parse(Data(request.utf8)) {
            case .incomplete:
                XCTAssertEqual("incomplete", want, name)
            case .rejected(let status):
                XCTAssertEqual(String(status.prefix(3)), want, name)
            case .accepted(let body):
                XCTAssertEqual("204", want, name)
                if c["events"] != nil { same(AgentServer.events(fromBody: body), c["events"], name) }
            }
        }
    }

    func testAgentDoorBodies() throws {
        let cases = try XCTUnwrap(load("agent-door.json")["bodies"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for c in cases {
            let name = c["name"] as? String ?? "?"
            let body = try JSONSerialization.data(withJSONObject: c["body"] as Any, options: [.fragmentsAllowed])
            let got = AgentServer.events(fromBody: body)
            if let n = c["count"] as? Int { XCTAssertEqual(got.count, n, name) } else { same(got, c["events"], name) }
        }
    }

    // MARK: Connect Claude Code

    func testConnectKeepsOtherHooks() throws {
        let cases = try XCTUnwrap(load("connect.json")["connect"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("typesong-\(UUID().uuidString).json")
        let backup = file.appendingPathExtension("before-typesong")
        defer { for f in [file, backup] { try? FileManager.default.removeItem(at: f) } }
        for c in cases {
            let command = try XCTUnwrap(c["command"] as? String), before = try XCTUnwrap(c["before"] as? [String])
            let settings = ["hooks": ["Stop": [["hooks": before.map { ["type": "command", "command": $0] }]]]]
            try JSONSerialization.data(withJSONObject: settings).write(to: file)
            _ = try Hook.install(command: command, at: file)
            let after = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: [String: [[String: [[String: Any]]]]]]
            let got = try XCTUnwrap(after?["hooks"]?["Stop"]).flatMap { ($0["hooks"] ?? []).compactMap { $0["command"] as? String } }
            XCTAssertEqual(got, try XCTUnwrap(c["kept"] as? [String]) + [command], c["name"] as? String ?? "?")
        }
    }

    // MARK: Codex

    func testCodexLines() throws {
        let cases = try XCTUnwrap(load("codex.json")["lines"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for c in cases {
            same(CodexWatcher.events(c["row"] as? [String: Any] ?? [:]), c["events"], c["name"] as? String ?? "?")
        }
    }

    func testCodexToolNames() throws {
        let cases = try XCTUnwrap(load("codex.json")["tool_names"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for c in cases {
            let name = c["name"] as? String ?? ""
            XCTAssertEqual(CodexWatcher.toolName(name, namespace: c["namespace"] as? String), c["want"] as? String, name)
        }
    }

    func testCodexNewestText() throws {
        let cases = try XCTUnwrap(load("codex.json")["newest_text"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for c in cases {
            let got = CodexWatcher.newestText(c["events"] as? [[String: Any]] ?? [], keep: c["keep"] as? Int ?? 0)
            same(got, c["want"], c["name"] as? String ?? "?")
        }
    }

    func testCodexSessionIDs() throws {
        let cases = try XCTUnwrap(load("codex.json")["session_ids"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for c in cases {
            XCTAssertEqual(CodexWatcher.sessionID(c["path"] as? String ?? ""), c["want"] as? String)
        }
    }
}
