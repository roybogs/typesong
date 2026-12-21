# Shared contract tests

The Mac host (Swift) and the Windows/Linux host (Rust) each
implement the agent door and the Codex watcher. The JSON files
here are the cases both must agree on. Each host runs every case:

- Swift: `swift test` (Tests/TypesongTests/ContractTests.swift)
- Rust: `cargo test` in desktop/src-tauri (tests in
  agent_server.rs, codex.rs and hook.rs, loader in contract.rs)

CI runs both on every pull request
(.github/workflows/contract.yml).

To change a behavior, change the case here first, then make
both hosts pass it.

## Files

- `agent-door.json`: raw HTTP requests to 127.0.0.1:47321 and
  the status each must get (`204`, `403`, `404`, `413`, `415`,
  `431`, or `incomplete` for "keep reading"). For a 204, the
  events the page receives. `bodies` are request bodies and the
  cleaned events they become.
- `codex.json`: Codex session-file rows and the events they
  play, tool-name mapping, the newest-text limit, and session
  ids from file names.
- `connect.json`: Connect Claude Code. `before` are the Stop
  hooks already in the user's settings, `command` is the one
  being connected, `kept` are the ones that must survive.

## Helpers inside the JSON

- `{"$repeat": "a", "times": 40}` is the string "a" 40 times.
- `{"$list": X, "times": 5}` is a list of 5 copies of X.
- A `request` given as a list is its parts joined.
- `count` instead of `events` checks only how many events came.

## Known differences not covered yet

- Cutting long strings: Swift counts grapheme clusters, Rust
  counts Unicode scalars. A flag emoji or an accent written as
  two code points is cut at a different place. ASCII and
  single-code-point text cut the same.
- A header sent twice: Swift uses the last copy, Rust the first.
- Codex reply content with a non-object item: Swift drops the
  whole reply, Rust plays the other items.
- The hook's events, and the rest of the Connect Claude Code
  settings merge (odd shapes, backup, permissions), live in
  Hook.swift and hook.rs and are not covered here yet.
