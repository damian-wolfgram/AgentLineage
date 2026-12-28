# Release notes

## v0.3.0 — Paired Macs (unpublished)

- Monitor directly paired Macs in one menu with per-machine health, sync age, live jobs and recent history.
- Use an existing trusted SSH connection over Tailscale. Pause sharing from Settings. Offline peers leave the live count automatically.
- Opt into sustained CPU, critical pressure and connectivity notifications separately on each viewer.
- [Pairing, shared fields and alert settings](docs/fleet.md)

## v0.2.1 — CPU and memory pressure

AgentLineage now shows how busy your Mac is alongside the number of active agents. Open the menu to see the last minute of CPU activity while you check jobs from Claude Code, Codex and Antigravity.

[Download AgentLineage for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.2.1/AgentLineage-0.2.1-macOS-arm64.zip) · [Install or build from source](https://github.com/damian-wolfgram/AgentLineage/blob/v0.2.1/README.md#install) · [Provider setup](https://github.com/damian-wolfgram/AgentLineage/blob/v0.2.1/docs/setup.md)

### What changed

- Read total CPU usage across all cores and the macOS memory pressure level in the menu bar.
- Open Live or History to see a one-minute chart. Each bar represents about three seconds. The newest sample appears on the right.
- Turn off **Show CPU and memory in menu bar** in Settings to keep the compact job count. The chart stays available in the panel.
- Run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --health` for a one-second reading in Terminal.

The indicators reflect the whole Mac. CPU samples stay in memory and reset after a long gap. Monitoring makes no model calls and does not change process priorities.

### Install or upgrade

Requires macOS 14 or later. The downloadable ZIP is for Apple silicon. It is ad hoc signed and has not been notarized by Apple. If macOS blocks it, use the source build instructions.

To upgrade, quit AgentLineage, replace the app in `~/Applications`, then reopen it. Existing jobs continue running. Keep your launcher link, Claude hooks and provider settings. To verify the ZIP, download `SHA256SUMS.txt` into the same folder and run `shasum -a 256 -c SHA256SUMS.txt`.

### Validation

Tested on two Apple silicon Macs. CPU readings agreed with macOS within one percentage point in the installation checks, and the pressure levels matched. Automated tests cover CPU counter rollover, missing readings, history limits, wake-up gaps and all pressure states.

[Full changes since v0.2.0](https://github.com/damian-wolfgram/AgentLineage/compare/v0.2.0...v0.2.1)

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
