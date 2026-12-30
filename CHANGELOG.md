# Release notes

## v0.7.3 — Claude quota refresh with Usage closed

- Read the five-hour and weekly limits through the Claude Desktop account menu when the chat has no usage button. Return to chat after the check.
- Refresh stale dashboard values and recognize “less than a minute ago” timestamps. Retry missed readings after 30 seconds.
- Read accessible minimized windows without raising them. Share fresh readings with paired Macs without sending model prompts.

## v0.7.2 — Claude Desktop limits and quota recovery

- Read Claude Desktop plan limits every five minutes using opt-in macOS Accessibility access. Share the resulting values with paired Macs.
- Use the Desktop Usage dashboard when the chat button is unavailable. Import a reading manually if needed.

- Recover verified results when Claude delays closing its output or writing the quota cache.
- Retry interrupted initialization with backoff. Keep automatic requests paused after missing or nonzero accounting.
- Share cache-only status between Macs and show older readings in hours and days.

## v0.7.1 — Launch recovery and update alerts

- Background Agents counts headless jobs and supported subagents. Hover over the count for details.
- SSH retries double from five seconds to five minutes per peer and reset after a successful exchange.
- Prefer the newer verified copy in `~/Applications` when opening a stale copy of v0.7.1 or later. Completed update backups use the `.backup` extension to keep them out of the app picker.
- A blue menu bar arrow and an **Install now** banner appear for available updates. Optional notifications announce a verified release once per build on each Mac.
- Fresh installations check for updates automatically. Installation and notifications remain opt-in. Existing preferences are preserved.

## v0.7.0 — A simpler menu bar

Switch between **Agents**, **Macs** and **Usage**. Open the separate Settings window from the footer or press ⌘, while the panel is open.

- Expand filters to narrow the agent list by provider, project or conversation.
- Compare Mac load and temperatures at a glance. Expand resources to inspect app activity or expand updates to check rollout details.
- See the lowest fresh quota per provider first. Expand each provider for additional limits and activity.
- Top app bars show CPU and GPU percentages or the share of physical memory used.

### Automatic Mac names

Paired Macs follow macOS computer name changes without a restart. The Macs tab, machine selectors, agent details and alerts use the new names. [Keep a fixed label or disable name sharing](docs/fleet.md#computer-names).

## v0.6.0 — Mac temperatures, memory and top apps

Open **Macs → Resources** to see what’s keeping a Mac busy. CPU and GPU temperatures stay visible when the panel is collapsed. Expand it to compare recent activity and find the apps using the most resources.

- Compare CPU, GPU and memory use over the last 20 samples, alongside memory pressure and uptime.
- Inspect wired and compressed memory, cached files and swap usage.
- Switch **Top apps** between CPU, GPU and memory to see up to five apps per category.

**Paired Macs** exchange system readings over the existing Tailscale SSH connection. Top app names and their measurements stay local by default. To share them with all paired Macs, enable **Settings → Share top app names and resource usage** on each sending Mac. Install v0.6.0 on both Macs for the full view.

Sensor availability varies by hardware and macOS version. A dash indicates an unavailable temperature. GPU rankings include only apps that expose counters.

[Download for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.6.0/AgentLineage-0.6.0-macOS-arm64.zip) · [Resource guide and screenshots](https://github.com/damian-wolfgram/AgentLineage/blob/v0.6.0/docs/resources.md) · [Updates and rollback](https://github.com/damian-wolfgram/AgentLineage/blob/v0.6.0/docs/updates.md)

Requires macOS 14 or later. The Mac app is ad hoc signed and has not been notarized by Apple. The release includes a SHA-256 checksum and a signed update manifest. Automatic updates restart only the monitor. Headless agents run independently.

## v0.5.3 — Paired update status in Terminal

Check update progress across paired Macs without opening the menu. Run this read-only command on a Mac with sharing enabled.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --fleet-updates
```

The command reads the same snapshots as **Macs → All Macs**. It shows the running version and last successful check, distinguishes a queued install from a scheduled update and hides stale schedules for offline peers. Terminal times are UTC. The Macs tab uses local time.

Automatic installation still uses the 15-minute receiving Mac delay. With both update switches enabled, v0.5.0 and later can pick up the signed patch automatically.

[Download for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.5.3/AgentLineage-0.5.3-macOS-arm64.zip) · [Update instructions](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.3/docs/updates.md#check-paired-macs-in-terminal)

Requires macOS 14 or later. The app is ad hoc signed and has no Apple notarization.

## v0.5.2 — Per-Mac update status

Open **Macs → All Macs** to compare the running AgentLineage version, last successful GitHub check and update status on each Mac. You can also select a single Mac. Times appear in the viewing Mac’s time zone.

[Download for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.5.2/AgentLineage-0.5.2-macOS-arm64.zip) · [Per-Mac status guide](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.2/docs/updates.md#read-update-status-in-macs) · [Four tab screenshots](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.2/README.md#four-tabs)

### Reading the schedule

- **Next check** shows when the Mac will look for releases.
- **Scheduled** shows the target version and earliest installation time. **Install pending** means the update is queued.
- **Last known** identifies offline readings. The schedule stays hidden until the Mac reconnects.

### Upgrade

Install v0.5.2 or later on both Macs to share update details. Older peers can still share job and health readings. On v0.5.0 or v0.5.1 with automatic installation enabled, the updater will pick up this signed release. To check sooner, open **Settings → Updates → Check for Updates Now** on each Mac.

For v0.4.2 or earlier, [install manually](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.2/README.md#install). The Apple silicon app requires macOS 14 or later. It is ad hoc signed and has no Apple notarization. To check a manual download, save the ZIP and `SHA256SUMS.txt` together and run `shasum -a 256 -c SHA256SUMS.txt` in that folder.

## v0.5.1 — Update check timing

AgentLineage now shows the last successful GitHub check and the next scheduled check or retry in UTC when you run the following command. It also tells you when checks are off or due.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --update-status
```

**Already on v0.5.0?** With both update switches enabled, the menu app will install this signed patch automatically. The receiving Mac waits 15 minutes from its own discovery of the release. To check sooner, use **Settings → Updates → Check for Updates Now**. Running agents use independent launchers.

**On v0.4.2 or earlier?** [Install manually](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.1/README.md#install) on each Mac. The Apple silicon app requires macOS 14 or later and is ad hoc signed without Apple notarization.

[Download the Mac app](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.5.1/AgentLineage-0.5.1-macOS-arm64.zip) · [Updates and rollback](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.1/docs/updates.md)

## v0.5.0 — Signed automatic updates and startup rollback

[Download AgentLineage for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.5.0/AgentLineage-0.5.0-macOS-arm64.zip) · [Screenshots](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.0/README.md#four-tabs) · [Update and recovery guide](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.0/docs/updates.md)

**Upgrading from v0.4.2 or earlier?** Install this release manually once on each Mac. Quit only the menu app, expand the ZIP, replace `~/Applications/AgentLineage.app` and reopen it. Running agents and their launchers continue independently.

### Choose how to update

Under **Settings → Updates**, enable automatic checks to look for stable GitHub releases every six hours. Turn on automatic installation to apply verified updates in the background. Both switches start off. **Check for Updates Now** lets you check on demand.

Each Mac downloads its own update. Paired Macs coordinate when connected, and the receiving Mac waits 15 minutes after discovering a release.

### Startup protection

AgentLineage verifies the signed manifest, ZIP and app bundle before switching versions. If the new monitor fails its startup check, the previous monitor restores the old app and blocks the failed build. For a crash after startup, follow the [manual recovery steps](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.0/docs/updates.md#manual-recovery).

We tested automatic installation and forced startup failure on two Macs with isolated signed releases. Both restored the original app byte for byte.

### Download details

Requires macOS 14 or later. The app is ad hoc signed and has no Apple notarization. [Build from source](https://github.com/damian-wolfgram/AgentLineage/blob/v0.5.0/README.md#build-from-source) if macOS blocks it.

To verify a manual download, save the ZIP and `SHA256SUMS.txt` in the same folder and run `shasum -a 256 -c SHA256SUMS.txt` there. The updater reads `AgentLineage-update.json` automatically.

## v0.4.2 — Automatic Claude Code compatibility checks

AgentLineage now checks Claude Code compatibility automatically after an update. Compatible versions can keep refreshing quota without a new AgentLineage release.

[Download for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.4.2/AgentLineage-0.4.2-macOS-arm64.zip) · [Installation](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.2/README.md#install) · [Four tab screenshots](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.2/README.md#four-tabs)

### Enable and verify

1. [Set up the launcher](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.2/README.md#set-up-the-launcher) and enable **Settings → Automatically refresh Claude quota**. Existing settings carry over.
2. Open **Usage** for the current result. Expand **Settings → Claude Code compatibility** to see results by version.
3. For paired Macs, enable refresh on both. The Mac that initiates SSH checks Claude and shares its reading over Tailscale.

### What happens after a Claude Code update

Before sending `/usage`, AgentLineage checks the version and built-in commands reported by the same Claude process. Every refresh must report zero model turns, tokens, API time and cost and produce fresh quota data. Incompatible versions pause, and temporary failures retry with increasing delays. Allow macOS notifications to receive pause alerts.

Live tests with Claude Code 2.1.355 and 2.1.358 reported zero tokens and $0 cost. Accounting arrives after the command finishes. AgentLineage cannot guarantee the first check on a future version will be free. [Verification and troubleshooting](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.2/docs/usage.md#verify-the-result)

### Install or upgrade

Requires macOS 14 or later. Quit the menu app, replace it in `~/Applications` and reopen it. Running jobs continue independently. The Apple silicon ZIP is ad hoc signed and has no Apple notarization. To verify the download, save both release assets in the same directory and run `shasum -a 256 -c SHA256SUMS.txt` there. [Build from source](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.2/README.md#build-from-source) if macOS blocks the app.

## v0.4.1 — Automatic Claude quota refresh

AgentLineage can now refresh Claude quota automatically. One Mac checks the subscription and shares the result with a paired Mac over Tailscale.

[Download for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.4.1/AgentLineage-0.4.1-macOS-arm64.zip) · [Setup and verification](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.1/docs/usage.md#automatic-claude-refresh) · [Screenshots](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.1/README.md#four-tabs)

### Enable automatic refresh

1. Confirm that the checking Mac runs **Claude Code 2.1.358** with `claude --version`. Automatic refresh is off by default and pauses on other versions. Manual `/usage` remains available.
2. [Install the launcher](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.1/README.md#set-up-the-launcher) and turn on **Settings → Automatically refresh Claude quota**. For two paired Macs sharing a subscription, enable the switch on both.
3. Open **Usage** to see the latest result. The Mac that initiates SSH runs the checks. Keep it awake and running AgentLineage.

### What changed

- Background checks run about every five minutes. Opening Usage can request a refresh after two minutes.
- The checking Mac validates Claude’s token and cost counters. Unavailable readings trigger longer retry intervals. Nonzero model accounting stops future automatic checks.
- Quota checks stay out of the agent count and shared job history.

### Validation

All three automatic checks in a two-Mac test reported zero model turns, zero input, output and cache tokens, and $0 cost. The scheduled interval measured 300.3 seconds. Both Macs displayed matching readings. These checks use Claude’s accounting after execution. They cannot guarantee future provider behavior.

### Install or upgrade

The ZIP requires Apple silicon and macOS 14 or later. Download [SHA256SUMS.txt](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.4.1/SHA256SUMS.txt) alongside it and run `shasum -a 256 -c SHA256SUMS.txt`. The app is ad hoc signed and has not been notarized by Apple. If macOS blocks it, [build from source](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.1/README.md#build-from-source).

Quit the menu app, replace it in `~/Applications` and reopen it. Upgrade both paired Macs. Existing launcher links, hooks and pairing settings carry over. Running agents continue independently.

[Changes since v0.4.0](https://github.com/damian-wolfgram/AgentLineage/compare/v0.4.0...v0.4.1)

## v0.4.0 — Usage tracking and quota alerts

AgentLineage v0.4.0 adds a Usage tab with remaining quota, reset countdowns and daily activity across paired Macs.

[Download the Apple silicon app](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.4.0/AgentLineage-0.4.0-macOS-arm64.zip) · [View all four tabs](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.0/README.md#four-tabs) · [Usage and notification setup](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.0/docs/usage.md)

### What changed

- **Agents** groups live and finished jobs by conversation. **Macs** shows CPU, memory pressure and connection status for each machine.
- **Usage** shows Claude and Codex activity by model, plus Antigravity conversation counts and Gemini group limits. Matching account and quota windows appear once across paired Macs.
- **Settings** adds independent alerts at 50%, 25% and 10% remaining. Enable them on the Mac where you want banners and allow notifications when prompted.

### Setup and limitations

Run `/usage` in Claude Code to refresh its cache. Codex and Antigravity quota checks run about every five minutes. Readings older than 15 minutes stop triggering alerts. Antigravity quota matching is device-specific. Daily counts include cache activity and can differ from billing totals.

Paired Macs now exchange aggregate usage, model names, reset times and hashed account references. [Review shared data and pairing instructions](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.0/docs/fleet.md).

### Install or upgrade

The ZIP requires an Apple silicon Mac running macOS 14 or later. Download [SHA256SUMS.txt](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.4.0/SHA256SUMS.txt) alongside the ZIP and run `shasum -a 256 -c SHA256SUMS.txt`. The app is ad hoc signed and has not been notarized by Apple. If macOS blocks it, [build from source](https://github.com/damian-wolfgram/AgentLineage/blob/v0.4.0/README.md#build-from-source).

Quit the menu app, replace it in `~/Applications` and reopen it. Upgrade both paired Macs. Your launcher, provider hooks and pairing settings carry over. Running jobs continue independently.

### Validation

Build 7 was tested on two Macs over Tailscale. Five quota readings matched the provider data and reset times agreed within one second. Daily activity was checked against local records. Both Macs logged notification banners. Automated tests cover shared limits, model-specific quotas, stale readings, thresholds and reset behavior.

[Changes since v0.3.0](https://github.com/damian-wolfgram/AgentLineage/compare/v0.3.0...v0.4.0)

## v0.3.0 — Paired Macs and configurable notifications

Monitor Claude Code, Codex and Antigravity across paired Macs from either menu bar. See which Mac is busy, follow each job to its parent conversation and choose where to receive alerts.

[Download for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.3.0/AgentLineage-0.3.0-macOS-arm64.zip) · [Installation](https://github.com/damian-wolfgram/AgentLineage/blob/v0.3.0/README.md#install) · [Pair Macs over Tailscale](https://github.com/damian-wolfgram/AgentLineage/blob/v0.3.0/docs/fleet.md) · [Provider setup](https://github.com/damian-wolfgram/AgentLineage/blob/v0.3.0/docs/setup.md)

### What changed

- Filter Live and History by Mac. Each machine shows its CPU trend, memory pressure, live jobs and last sync.
- Exchange snapshots over one existing SSH connection on Tailscale. Stale peers leave the live count after 16 seconds and reconnect automatically.
- Choose a CPU threshold and duration, enable critical memory alerts, or get notified when a paired Mac goes offline and returns. [Notification settings](https://github.com/damian-wolfgram/AgentLineage/blob/v0.3.0/docs/fleet.md#notifications) start off on each viewer.
- Check sync status with `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --fleet`.

Pairing is optional. Shared metadata includes task labels, project names and session IDs. Prompts, responses and full paths stay local. Conversation titles appear when the viewing Mac has the matching Codex entry.

### Install or upgrade

The download requires Apple silicon and macOS 14 or later. The app is ad hoc signed and has not been notarized by Apple. If macOS blocks it, [build from source](https://github.com/damian-wolfgram/AgentLineage/blob/v0.3.0/README.md#build-from-source).

Download [SHA256SUMS.txt](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.3.0/SHA256SUMS.txt) beside the ZIP and run `shasum -a 256 -c SHA256SUMS.txt`. Quit the menu app, replace it in `~/Applications` and reopen it. Existing jobs continue running. Keep the launcher link and provider hooks.

### Validation

Tested two-way sync, parent IDs, offline expiry and reconnection on two Macs over Tailscale. Automated tests cover privacy filtering, alert timing, recovery and deduplication. Delivery of macOS notification banners has not been verified.

[Full changes since v0.2.1](https://github.com/damian-wolfgram/AgentLineage/compare/v0.2.1...v0.3.0)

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
