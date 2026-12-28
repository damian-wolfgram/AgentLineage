![AgentLineage — See which Codex thread launched each headless Claude job. Mac menu bar preview with three example jobs.](docs/agentlineage.png)

# AgentLineage

When several Codex conversations run Claude Code in the background, a process list can tell you how many jobs are alive. AgentLineage shows **who launched each job, what you asked it to do, and where to find the result**.

[Install](#install) · [Connect Codex](#connect-codex) · [How tracking works](#how-tracking-works) · [Release notes](https://github.com/damian-wolfgram/AgentLineage/releases) · [MIT license](LICENSE)

## From a job to its conversation

Click the menu bar count to see live jobs grouped by Codex conversation. Expand a task for the requested model, elapsed time, process ID, folder and optional report. Use **Codex ↗** to request the original thread, or **Copy thread ID** if your desktop client doesn't handle the link.

<p align="center">
  <img src="docs/live.png" width="46%" alt="Three live jobs grouped under checkout redesign and search performance">
  <img src="docs/history.png" width="46%" alt="Expanded history entry with process details and an option to copy the thread ID">
</p>

*Sample sessions in light and dark mode. The menu bar count includes idle processes. History keeps seven days of results.*

## Install

Build locally on a Mac with macOS 14 or later, a recent Swift toolchain and the macOS SDK. Install Claude Code separately. Codex is needed for automatic conversation attribution. This preview is built from source and signed locally.

```sh
git clone https://github.com/damian-wolfgram/AgentLineage.git
cd AgentLineage
./test.sh
./build.sh
mkdir -p ~/Applications ~/.local/bin
ditto --noextattr build/AgentLineage.app ~/Applications/AgentLineage.app
ln -s ~/Applications/AgentLineage.app/Contents/Resources/agentlineage ~/.local/bin/agentlineage
open ~/Applications/AgentLineage.app
```

Look for the connected dots and a number in the menu bar. **Settings → Open at login** is optional. If signing fails in a synced folder, build in a local folder outside cloud storage.

## Connect Codex

Add this instruction to `~/.codex/AGENTS.md` and start a new session, or ask an existing session to reread the file.

> For authorized headless Claude Code launches, including retries and resumes, use `~/.local/bin/agentlineage "Short task label" -- -p …` in place of `claude -p …`. Preserve the inherited `CODEX_THREAD_ID`, arguments, working directory, input, output and permissions. Use a distinct label of at most 120 characters without private prompt text or credentials. If a report is expected, pass its path before `--`. Never rerun a job solely to register it.

For a manual check, run this **from a Codex shell**. The example makes one Claude request and consumes normal Claude usage.

```sh
~/.local/bin/agentlineage "Check attribution" -- -p --tools '' 'Reply with OK.'
```

Look in **History** for “Check attribution” under the current conversation. You can also inspect the local count and ten recent records without calling a model.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --status
```

To link a report, supply a path as the second argument. The shell or the job itself writes the file. For example, with an existing brief and a fresh output path:

```sh
~/.local/bin/agentlineage "Review navigation" review.md -- -p < brief.md > review.md
```

## How tracking works

| What you see | What it means |
| --- | --- |
| Captured thread ID | The launcher recorded the inherited `CODEX_THREAD_ID` at startup. Jobs remain registered when the menu app is closed. |
| Inferred from folder | The monitor found an unwrapped CLI session in a recognized Codex visualization directory. The folder is a clue and may belong to a different conversation. |
| Unlinked | No usable thread ID was available. A job started from an ordinary terminal usually lands here. |
| Completed / Exit | The process returned zero or a specific nonzero exit code. Review the report to judge the work itself. |
| Ended | The process disappeared without a recorded exit code. |

The app checks local process start times and Claude session metadata about every three seconds. It reads `~/.claude/sessions` for CLI activity and `~/.codex/session_index.jsonl` for conversation titles. Short unwrapped jobs can fall between scans. Remote jobs, other configuration roots and subagents sharing one process are outside this preview. Desktop link handling and these local data formats may change between versions.

## Privacy and removal

Monitoring runs locally and makes no model calls. AgentLineage saves labels, paths, thread IDs, process details and the requested model when supplied in `~/Library/Application Support/AgentLineage/Runs`. It does not archive prompts or responses. Labels, screenshots and local status output can still contain private information. Use fictional examples in public issues.

To uninstall, disable Open at Login, quit the app, remove the instruction and the launcher symlink, and move the app to Trash. Remove the Runs folder separately if you want to discard history.

[Contributing](CONTRIBUTING.md) · [MIT](LICENSE) · Independent project by [Damian Wolfgram](https://github.com/damian-wolfgram).
