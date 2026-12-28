# Release notes

## v0.2.0 — Claude, Codex and Antigravity

AgentLineage now follows local headless jobs across three providers. Open the menu to see the parent conversation, narrow the list to a project, and find the report after a job finishes.

### What changed

- Discover local Claude Code, Codex and Antigravity CLI jobs. Filter Live and History by provider, project or conversation.
- Track nested launches with a parent label and attribution details. The original Claude launcher syntax still works.
- See individual Claude subagents through optional start and stop hooks.
- Match Antigravity subagents to their launching session using native conversation IDs and structured CLI events. The monitor handles waiting parents and missing child timestamps.
- Inspect up to 25 jobs from Terminal with `--status`.

### Install or upgrade

[Download the Apple silicon ZIP](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.2.0/AgentLineage-0.2.0-macOS-arm64.zip) · [Installation and source build](https://github.com/damian-wolfgram/AgentLineage/blob/v0.2.0/README.md#install) · [Provider setup](https://github.com/damian-wolfgram/AgentLineage/blob/v0.2.0/docs/setup.md)

Requires macOS 14 or later. The Apple silicon app is ad hoc signed and has not been notarized by Apple. Build from source if macOS blocks the download or you need a different architecture. The release includes `SHA256SUMS.txt`. To check the download, place both files in the same directory and run `shasum -a 256 -c SHA256SUMS.txt`.

Upgrading from v0.1 keeps the existing seven-day history. Quit the menu app, replace it in the same location, and reopen it. The existing launcher symlink will continue to work. Enable Claude hooks separately if you want internal subagent tracking.

### Validation and limits

The local suite passed on Apple silicon. Live checks covered Claude, Codex and Antigravity process discovery, plus Claude and Antigravity subagent attribution through completion. Short unregistered jobs can fall between scans. Antigravity activity depends on local metadata freshness. Codex conversation links depend on the installed desktop client. Intel builds and end-to-end desktop deep links were not verified.

[Changes since the first preview](https://github.com/damian-wolfgram/AgentLineage/compare/v0.1.0-preview.1...v0.2.0)
