![AgentLineage — Track agents, CPU usage and memory pressure on your Mac.](docs/agentlineage.png)

# AgentLineage

**Track Claude Code, Codex and Antigravity from the Mac menu bar.** See how many jobs are running, which conversation started each one, and whether your Mac has room for more work. Monitoring makes no model calls.

**v0.3 local build** — [Pair Macs over Tailscale and configure notifications](docs/fleet.md). The public download below is still v0.2.1.

[Download v0.2.1 for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.2.1/AgentLineage-0.2.1-macOS-arm64.zip) · [Build from source](#build-from-source) · [Provider setup](#provider-setup) · [Release notes](https://github.com/damian-wolfgram/AgentLineage/releases/tag/v0.2.1)

<p align="center">
  <img src="docs/live.png" width="46%" alt="Live view showing 87% CPU, a memory pressure warning and three jobs across providers">
  <img src="docs/history.png" width="46%" alt="Dark mode history showing normal memory pressure, 38% CPU and an expanded job">
</p>

*Sample jobs in light and dark mode. Filter by provider, project or conversation. Expand a row to see how AgentLineage identified the parent.*

## CPU and memory pressure

The CPU percentage covers all cores on this Mac. The chart shows up to one minute of activity, with a new sample every three seconds and the latest on the right. The chart resets after a long gap. Paired Macs cache the most recent shared samples.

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

**Upgrading from v0.2.0 or v0.1?** Quit AgentLineage before replacing the app. Running jobs continue independently. Existing history, provider settings and Claude hooks carry over. Keep the existing launcher link if it points to the same app.

### Apple silicon download

1. Download the [Mac ZIP](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.2.1/AgentLineage-0.2.1-macOS-arm64.zip) and expand it in Finder.
2. Move `AgentLineage.app` to the Applications folder in your home directory (`~/Applications`). Create the folder if needed.
3. Open the app. Look for the connected dots, job count and system readings in the menu bar.

The ZIP is ad hoc signed and has not been notarized by Apple. If macOS blocks it, build from source below. The [release](https://github.com/damian-wolfgram/AgentLineage/releases/tag/v0.2.1) includes a SHA-256 checksum.

### Build from source

Use a recent Swift toolchain and the macOS SDK. The build targets the architecture of your Mac. Run these commands from a local folder outside cloud storage.

```sh
git clone --branch v0.2.1 --depth 1 https://github.com/damian-wolfgram/AgentLineage.git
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

- **Live** counts observed jobs and subagents. A parent and child can both appear. Processes can remain live while idle.
- **History** covers seven days. Completed means exit code zero. Ended means the exit code was unavailable. Antigravity native rows use reported activity and estimated freshness.
- **Codex ↗** asks your desktop client to open the conversation. Use **Copy thread ID** if the client cannot navigate there.
- **Reveal report** becomes available when a registered report exists. For example, `~/.local/bin/agentlineage "Review navigation" review.md -- -p < brief.md > review.md` links the output file written by your shell.

Jobs on unpaired Macs, unsupported internal agents and short unregistered jobs may be missing. Folder matches are marked inferred. [How tracking works](docs/tracking.md) explains the evidence and limits for each provider.

## Privacy and removal

AgentLineage stores local records under `~/Library/Application Support/AgentLineage/Runs`. They can include task labels, paths, provider and model names, process details, IDs and timestamps. The monitor does not archive prompt bodies or replies. Use non-sensitive labels and redact screenshots and status output before sharing.

To uninstall, disable Open at Login, remove the AgentLineage hook entries and any launch instructions you added, then quit the app. Remove its launcher symlink and move the app to Trash. Delete the Fleet and Runs folders separately if you want to discard local history.

[Contributing](CONTRIBUTING.md) · [MIT license](LICENSE) · Independent project by [Damian Wolfgram](https://github.com/damian-wolfgram)
