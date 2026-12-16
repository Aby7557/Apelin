# Apelin

## Abyss fork notes

This fork adds an OpenAI-compatible endpoint protocol choice (`openai-completions` or `openai-responses`). Legacy credentials without the setting continue to use Chat Completions. Responses use HTTP/SSE, not WebSockets. `supportsStrictMode = true` means the endpoint accepts the field; requests send `strict: false` to preserve optional tool arguments. Dependency pins follow the upstream lockfile (the current `kwwk` revision is in `Package.resolved`), so do not pin an older release while syncing upstream.

When updating upstream, retain `Packages/ApelinAgent/Sources/ApelinAgent/Session/ProviderConfiguration.swift` and `Packages/ApelinAgent/Tests/ApelinAgentTests/AbyssResponsesProviderTests.swift` fork behavior/tests. Responses and proxy vision capabilities must still be verified against real endpoint implementations; CI fixtures alone do not establish service compatibility.

On-device iOS 16.0+ jailbroken IDE for roothide and rootless bootstraps (`apelind` thin on-demand proxy -> `apelind-session` -> workers).

## Commands

- `make check` — static project, packaging, string, accessibility, and source checks
- `make harness` — macOS host and SwiftPM tests
- `make format` — run `swiftformat`
- `Scripts/audit-objc-selectors.sh <products-dir>` — ObjC selector audit
