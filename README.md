![AgentLineage — Track agents, CPU usage and memory pressure on your Mac.](docs/agentlineage.png)

# AgentLineage

**Track Claude Code, Codex and Antigravity from the macOS menu bar.** See which conversation started each job, how much quota remains and when it resets. Use one Mac or pair several over Tailscale.

[Download v0.6.0 for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.6.0/AgentLineage-0.6.0-macOS-arm64.zip) · [Install](#install) · [Build from source](#build-from-source) · [Release notes](https://github.com/damian-wolfgram/AgentLineage/releases/tag/v0.6.0)

## What’s new in v0.6.0

Open **Macs → Resources** to see which apps are keeping a Mac busy. CPU and GPU temperatures remain visible when collapsed. Expand the panel for activity graphs, memory details, swap usage and uptime. Switch **Top apps** between CPU, GPU and memory to see the five highest readings in each category.

On paired Macs, system readings travel over the existing SSH connection. App names and their usage stay local unless you enable **Settings → Share top app names and resource usage** on the sending Mac. This shares the rankings with all configured peers.

[Read the resource guide](docs/resources.md) · [Check paired Mac versions](docs/updates.md#check-paired-macs-in-terminal)

## Automatic updates and rollback

**Coming from v0.4.2 or earlier?** [Install v0.6.0 manually](#install) once on each Mac. Running agents continue independently while you replace the menu app.

In **Settings → Updates**, turn on **Automatically check for updates** to check GitHub every six hours. Enable **Automatically install updates** to apply signed releases in the background. Both switches start off. You can also choose **Check for Updates Now**.

Paired Macs coordinate installation when connected. The receiving Mac waits 15 minutes after discovering a release. If the replacement fails its startup check, the previous monitor restores the original app and blocks that build.

[Set up updates](docs/updates.md#set-up-each-mac) · [How rollback works](docs/updates.md#automatic-rollback) · [Restore a backup](docs/updates.md#manual-recovery)

## Automatic Claude Code compatibility checks

When Claude Code updates, AgentLineage checks whether the new version supports the built-in `/usage` command. Compatible updates can continue refreshing quota without waiting for another AgentLineage release.

1. [Install the launcher](#set-up-the-launcher) and turn on **Settings → Automatically refresh Claude quota**. The switch starts off. If you already enabled it, leave it on.
2. Open **Usage** to see the current version and result. Checks run about every five minutes. Opening Usage can request an earlier check after two minutes.
3. Expand **Settings → Claude Code compatibility** for results by version. On paired Macs, the Mac that initiates SSH checks Claude and shares the reading.

If Claude reports model activity or omits required accounting, AgentLineage pauses automatic checks for that version. Temporary failures retry with increasing delays. Live tests with Claude Code 2.1.355 and 2.1.358 reported zero turns, zero tokens and $0 cost. Accounting is available only after a check finishes, so the first check on a future version carries some risk.

[Setup and troubleshooting](docs/usage.md#automatic-claude-refresh) · [What happens after an update](docs/usage.md#when-claude-code-updates)

## Four tabs

| Agents | Macs |
| :--- | :--- |
| [![Live jobs grouped by parent conversation](docs/agents.png)](docs/agents.png) | [![Temperatures, hardware activity, memory and top apps](docs/resources.png)](docs/resources.png) |
| [Set up providers](docs/setup.md) and filter live jobs or history by project, provider and conversation. | [Pair Macs](docs/fleet.md) to compare [resources](docs/resources.md), connectivity and [update status](docs/updates.md#read-update-status-in-macs). |
| **Usage** | **Settings** |
| [![Claude refresh status, remaining quota, reset countdowns and activity](docs/usage.png)](docs/usage.png) | [![Notifications, optional app sharing and usage alerts](docs/settings.png)](docs/settings.png) |
| [Set up usage tracking](docs/usage.md) and see today’s counts alongside provider limits. | [Manage updates](docs/updates.md), [review compatibility](docs/usage.md#when-claude-code-updates) and [configure notifications](docs/usage.md#alerts). |

*Screenshots use sample data. Select an image to view it at full size.*

## Usage tracking

Open **Usage** to see the most recent provider readings. On paired Macs, **All Macs** combines local activity and shows a shared quota once when the account and window match.

| Provider | Today | Remaining quota |
| --- | --- | --- |
| Claude Code | Responses and tokens by model | Use automatic refresh or run `/usage` for five-hour, weekly and available model-specific limits. |
| Codex | Token reports and tokens by model | The Codex app server supplies rate-limit windows and reset times. |
| Antigravity | Conversations modified today | The CLI supplies Gemini group quotas. It does not supply per-model token totals here. |

Daily counts include cached tokens and can differ from billing totals. Quota bars show the percentage **remaining**. [Read about refresh timing, data sources and privacy](docs/usage.md).

## Monitor multiple Macs

Install the app on each Mac and [pair them over Tailscale](docs/fleet.md) using an existing SSH connection. One connection carries updates both ways about every five seconds. The menu bar shows the total live count, highest CPU usage and worst known memory pressure. Open the menu to see which Mac needs attention.

Use [All Macs](docs/macs.png) to check versions and update timing. Run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --fleet-updates` for a read-only summary in Terminal.

If a Mac stops reporting for more than 16 seconds, its jobs leave the live count. AgentLineage reconnects automatically. History includes up to 200 recent finished jobs per peer.

## Configurable notifications

In **Settings**, select **50%**, **25%** or **10%** under **Notify when quota falls to**. You can select more than one. Allow notifications when macOS prompts you. A fresh reading that already falls below a selected level can trigger a banner immediately.

Under **Notifications on this Mac**, choose sustained CPU usage, critical memory pressure or paired-Mac connectivity alerts. All alerts start off on a fresh install. [Configure quota alerts and desktop banners](docs/usage.md#alerts) · [Health and connectivity thresholds](docs/fleet.md#notifications)

## CPU and memory pressure

Each CPU percentage covers all cores on the indicated Mac. The chart shows up to one minute of activity, with a new sample every three seconds and the latest on the right. The chart resets after a long gap. Paired Macs cache the most recent shared samples.

| Menu bar | macOS memory pressure |
| --- | --- |
| MEM ✓ | Normal |
| MEM ⚠ | Warning |
| MEM ‼ | Critical |
| MEM ? | Reading unavailable |

These indicators cover the whole system, including apps outside AgentLineage. They never change how jobs are scheduled. To keep just the job count in the menu bar, turn off **Settings → Show CPU and memory in menu bar**. Both readings remain in the panel.

For a one-second sample in Terminal, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --health`.

## Install

Requires macOS 14 or later. Choose the download or source build, then set up the launcher. Install and sign in to only the provider CLIs you plan to use.

**Manual upgrade** · Quit AgentLineage before replacing the app. Running jobs continue independently. Existing history, provider settings, pairings and Claude hooks carry over. Upgrade both ends of a pairing to share usage. Keep the existing launcher link if it points to the same app.

### Apple silicon download

1. Download the [Mac ZIP](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.6.0/AgentLineage-0.6.0-macOS-arm64.zip) and expand it in Finder.
2. Move `AgentLineage.app` to the Applications folder in your home directory (`~/Applications`). Create the folder if needed.
3. Open the app. Look for the connected dots, job count and system readings in the menu bar.

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks it, build from source below. The [release](https://github.com/damian-wolfgram/AgentLineage/releases/tag/v0.6.0) includes a SHA-256 checksum. Download [SHA256SUMS.txt](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.6.0/SHA256SUMS.txt) alongside the ZIP and run `shasum -a 256 -c SHA256SUMS.txt` in that folder.

### Build from source

Use a recent Swift toolchain and the macOS SDK. The build targets the architecture of your Mac. Run these commands from a local folder outside cloud storage.

```sh
git clone --branch v0.6.0 --depth 1 https://github.com/damian-wolfgram/AgentLineage.git
cd AgentLineage
./test.sh
./build.sh
mkdir -p ~/Applications
ditto --noextattr build/AgentLineage.app ~/Applications/AgentLineage.app
open ~/Applications/AgentLineage.app
```

### Set up the launcher

Automatic discovery starts when the app opens. The launcher adds task labels, exit codes and available parent IDs. It also records short jobs that might finish between scans.

```sh
mkdir -p ~/.local/bin
ln -s ~/Applications/AgentLineage.app/Contents/Resources/agentlineage ~/.local/bin/agentlineage
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --status
```

If the link already exists, inspect it with `ls -l ~/.local/bin/agentlineage` before changing it. The status command shows the counts and up to 25 rows without starting a provider. **Settings → Open at login** is optional.

## Provider setup

| Provider | Automatic discovery | For more detail |
| --- | --- | --- |
| [Claude Code](docs/setup.md#claude-code) | Print mode and local SDK CLI sessions | Add start and stop hooks for subagents sharing a process. |
| [Codex](docs/setup.md#codex) | Local `codex exec` and `codex e` | Preserve the originating Codex thread ID across launches. |
| [Antigravity](docs/setup.md#antigravity) | Local `agy` print mode and compatible native child records | Match child IDs to the exact launch with structured events. |

The following examples invoke the providers and can consume usage. Run the Codex example from a trusted Git repository.

```sh
~/.local/bin/agentlineage "Claude check" -- -p --tools "" "Reply only with OK."
~/.local/bin/agentlineage --provider codex "Codex check" -- exec --sandbox read-only "Reply only with OK."
~/.local/bin/agentlineage --provider agy "Antigravity check" -- --output-format stream-json -p "Reply only with OK."
```

Check **History** for each label after the command finishes. A job started directly in Terminal may have no parent conversation. To verify a conversation link, launch it from that conversation. See the [setup and verification guide](docs/setup.md) for hook configuration, Codex instructions and live subagent checks.

## Reading the menu

- **Agents → Live** counts observed jobs and subagents. A parent and child can both appear. Processes can remain live while idle.
- **Agents → History** covers seven days of local jobs. Completed means exit code zero. Ended means the exit code was unavailable. Antigravity native rows use reported activity and estimated freshness.
- **Codex ↗** asks your desktop client to open the conversation. Use **Copy thread ID** if the client cannot navigate there.
- **Reveal report** becomes available when a registered report exists. For example, `~/.local/bin/agentlineage "Review navigation" review.md -- -p < brief.md > review.md` links the output file written by your shell.

Jobs on unpaired Macs, unsupported internal agents and short unregistered jobs may be missing. Folder matches are marked inferred. [How tracking works](docs/tracking.md) explains the evidence and limits for each provider.

## Privacy and removal

AgentLineage stores local records under `~/Library/Application Support/AgentLineage/Runs`. They can include task labels, paths, provider and model names, process details, IDs and timestamps. The monitor does not archive prompt bodies or replies. Use non-sensitive labels and redact screenshots and status output before sharing.

Pairing is optional. Paired Macs cache health samples, job metadata and [usage summaries](docs/usage.md#privacy-and-verification) in the Fleet folder beside Runs. [Review the shared fields and unpairing instructions](docs/fleet.md#what-appears) before connecting.

To uninstall, disable Open at Login, remove the AgentLineage hook entries and any launch instructions you added, then quit the app. Remove its launcher symlink and move the app to Trash. The Updates folder contains previous app bundles saved by the updater. Remove Updates, Fleet and Runs separately if you want to discard backups and local history.

[Contributing](CONTRIBUTING.md) · [MIT license](LICENSE) · Independent project by [Damian Wolfgram](https://github.com/damian-wolfgram)
