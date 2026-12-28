![AgentLineage — Follow headless jobs across Claude, Codex and Antigravity.](docs/agentlineage.png)

# AgentLineage

AgentLineage puts the number of live local jobs in the Mac menu bar. Click to see which conversation started each task, filter by provider or project, and open a job’s folder or report. The monitor makes no model calls.

**v0.2 local preview** · [Install](#install) · [Launch jobs](#launch-jobs) · [Tracking details](docs/tracking.md) · [MIT license](LICENSE)

<p align="center">
  <img src="docs/live.png" width="46%" alt="Provider, project and conversation filters with three running jobs">
  <img src="docs/history.png" width="46%" alt="Expanded job details and actions in the history tab">
</p>

*Fictional examples in light and dark mode.*

## What shows up

| Provider | Detected automatically | Optional integration |
| --- | --- | --- |
| Claude Code | Local print-mode jobs and SDK CLI sessions | Claude hooks for individual subagents |
| Codex | Local `codex exec` and `codex e` | Inherited Codex thread ID via the launcher |
| Antigravity | Local `agy -p`, `--print` and `--prompt` jobs | Native child conversations when compatible local summaries exist |

Raw jobs may show a folder or parent process instead of a task name. Use the launcher to capture a task label, exact exit status and available parent IDs. Existing v0.1 commands and records still work.

## Install

Build locally on a Mac with macOS 14 or later, a recent Swift toolchain and the macOS SDK. Install whichever provider CLIs you use separately. This preview is built from source and signed locally.

```sh
./test.sh
./build.sh
mkdir -p ~/Applications ~/.local/bin
ditto --noextattr build/AgentLineage.app ~/Applications/AgentLineage.app
ln -s ~/Applications/AgentLineage.app/Contents/Resources/agentlineage ~/.local/bin/agentlineage
open ~/Applications/AgentLineage.app
```

Look for the connected dots and a number in the menu bar. **Settings → Open at login** is optional. If signing fails in a synced folder, build in a local folder outside cloud storage.

Run the install commands from the extracted v0.2 source directory. For upgrades, quit the menu app before replacing the bundle. Keep the existing symlink if it already points at the launcher. Quitting the monitor leaves jobs running.

## Launch jobs

The launcher takes a short task name, an optional report path and the provider’s normal arguments after `--`. These examples invoke providers and can consume usage.

```sh
~/.local/bin/agentlineage "Check accessibility" -- -p < brief.md
~/.local/bin/agentlineage --provider codex "Review tests" -- exec "Review test coverage"
~/.local/bin/agentlineage --provider agy "Check documentation" -- -p "Check the README examples"
```

To link an output file, run `~/.local/bin/agentlineage "Review navigation" review.md -- -p < brief.md > review.md`. The shell writes the file. The launcher keeps stdin, stdout, stderr and process exit status.

For Codex, add this instruction to `~/.codex/AGENTS.md` and ask running sessions to reread it.

> For authorized local headless CLI launches, use `~/.local/bin/agentlineage --provider PROVIDER "Short task label" -- ARGS`. Replace PROVIDER with claude, codex or agy. Preserve the original arguments, working directory, inherited CODEX_THREAD_ID, permissions and streams. Use non-sensitive labels of at most 120 characters. Do not repeat work just to register a job.

**Settings → Copy hook configuration** provides optional Claude subagent hooks. [Read the integration guide](docs/tracking.md) before merging them into Claude settings.

## Activity and history

Use **Live** and **History** to see active jobs or the previous seven days. Expand a row for its attribution source, process details and available links. **Codex ↗** requests the original thread from the local URL handler. Copy the thread ID if navigation is unsupported. A zero exit means the process completed successfully. **Ended** means no exit code was available.

To inspect the count and up to 25 jobs from Terminal, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --status`.

## Privacy and removal

Job records in `~/Library/Application Support/AgentLineage/Runs` can include labels, paths, process information, model, parent IDs and timestamps. The monitor does not archive prompt bodies or responses. Keep private content out of labels, screenshots and public issues.

To uninstall, disable Open at Login, remove any AgentLineage hooks and launch instructions, quit the monitor, remove the launcher symlink and move the app to Trash. Delete the Runs folder separately to discard local records.

[Contributing](CONTRIBUTING.md) · [MIT](LICENSE) · Independent project by [Damian Wolfgram](https://github.com/damian-wolfgram).
