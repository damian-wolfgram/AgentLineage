![AgentLineage — Follow headless jobs across Claude, Codex and Antigravity.](docs/agentlineage.png)

# AgentLineage

**See which conversation started each background job.** AgentLineage puts a live count in the Mac menu bar. Click it to find a task, see its parent, or open its working folder and report. Monitoring runs locally and makes no model calls.

[Download v0.2.0 for Apple silicon](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.2.0/AgentLineage-0.2.0-macOS-arm64.zip) · [Build from source](#build-from-source) · [Provider setup](#provider-setup) · [Release notes](https://github.com/damian-wolfgram/AgentLineage/releases/tag/v0.2.0)

<p align="center">
  <img src="docs/live.png" width="46%" alt="Live view with a Codex job, its Claude child and an Antigravity subagent">
  <img src="docs/history.png" width="46%" alt="Dark mode history showing a completed review, its parent thread and an unsuccessful test">
</p>

*Sample jobs in light and dark mode. Filter by provider, project or conversation. Expand a row to see how AgentLineage identified the parent.*

## Install

Requires macOS 14 or later. Choose the download or source build, then set up the launcher. Install and sign in to only the provider CLIs you plan to use.

**Upgrading from v0.1?** Quit AgentLineage before replacing the app. Running jobs continue independently. Existing records and Claude launcher commands still work. Keep the existing launcher link if it points to the same app.

### Apple silicon download

1. Download the [Mac ZIP](https://github.com/damian-wolfgram/AgentLineage/releases/download/v0.2.0/AgentLineage-0.2.0-macOS-arm64.zip) and expand it in Finder.
2. Move `AgentLineage.app` to the Applications folder in your home directory (`~/Applications`). Create the folder if needed.
3. Open the app. Look for the connected dots and a number in the menu bar.

The ZIP is ad hoc signed and has not been notarized by Apple. If macOS blocks it, build from source below. The [release](https://github.com/damian-wolfgram/AgentLineage/releases/tag/v0.2.0) includes a SHA-256 checksum.

### Build from source

Use a recent Swift toolchain and the macOS SDK. The build targets the architecture of your Mac. Run these commands from a local folder outside cloud storage.

```sh
git clone --branch v0.2.0 --depth 1 https://github.com/damian-wolfgram/AgentLineage.git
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

## System indicators in v0.2.1

The menu bar shows the live count, system-wide CPU usage across all cores and macOS memory pressure for this Mac. **MEM ✓** means normal, **⚠** means warning, **‼** means critical and **?** means unavailable. These readings do not change job scheduling.

Open the menu for a one-minute CPU chart with the newest sample on the right. Samples are taken every three seconds, kept in memory and reset after a long gap. To keep only the job count in the menu bar, disable **Show CPU and memory in menu bar** in Settings. The panel still displays both readings. Use `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --health` for a one-second sample.

## Reading the menu

- **Live** counts observed jobs and subagents. A parent and child can both appear. Processes can remain live while idle.
- **History** covers seven days. Completed means exit code zero. Ended means the exit code was unavailable. Antigravity native rows use reported activity and estimated freshness.
- **Codex ↗** asks your desktop client to open the conversation. Use **Copy thread ID** if the client cannot navigate there.
- **Reveal report** becomes available when a registered report exists. For example, `~/.local/bin/agentlineage "Review navigation" review.md -- -p < brief.md > review.md` links the output file written by your shell.

Remote jobs, unsupported internal agents and short unregistered jobs may be missing. Folder matches are marked inferred. [How tracking works](docs/tracking.md) explains the evidence and limits for each provider.

## Privacy and removal

AgentLineage stores local records under `~/Library/Application Support/AgentLineage/Runs`. They can include task labels, paths, provider and model names, process details, IDs and timestamps. The monitor does not archive prompt bodies or replies. Use non-sensitive labels and redact screenshots and status output before sharing.

To uninstall, disable Open at Login, remove the AgentLineage hook entries and any launch instructions you added, then quit the app. Remove its launcher symlink and move the app to Trash. Delete the Runs folder separately if you want to discard local history.

[Contributing](CONTRIBUTING.md) · [MIT license](LICENSE) · Independent project by [Damian Wolfgram](https://github.com/damian-wolfgram)
