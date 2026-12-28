# Tracking and limits

## Where the relationship comes from

The launcher captures the inherited Codex thread UUID. Registered nested jobs can also link to a living parent through its process ID and start time. If supplied by the caller, a valid `CLAUDE_CODE_SESSION_ID` or `AGENTLINEAGE_ANTIGRAVITY_ID` can name the originating conversation. Only set these when you know the actual session ID.

The automatic scanner checks local process names about every three seconds. For matching clients it checks invocation flags in memory, then reads process start time, working directory and ancestry. It does not persist command lines or parse process environments. A shared application process is insufficient evidence for a specific thread. Folder matches under Codex visualization directories are marked inferred. Missing evidence produces an unknown origin.

The project filter uses the closest enclosing Git working directory or the working folder when no Git root is found. A conversation filter uses the group shown above each job. A registered parent and a separate child can both count as live. Short jobs between scans, custom executable names, restricted process inspection, remote jobs and internal agents with no supported event or metadata can escape discovery.

## Claude Code

The monitor reads local CLI metadata from `~/.claude/sessions`. To track subagents sharing one process, merge the two event arrays in [claude-hooks.json](../Integrations/claude-hooks.json) into the corresponding entries under `hooks` in `~/.claude/settings.json`. Preserve any existing hooks. Install the launcher first. Start a new Claude session and check the hook configuration. Remove only those entries to disable the integration.

The handler reads [Claude lifecycle events](https://code.claude.com/docs/en/hooks) on stdin and decodes only the session ID, agent ID, agent type, working directory and event name. It associates starts and stops with a local Claude parent. A missed stop can leave a child visible until the parent exits. Internal helper agents may also emit these events.

## Codex

The monitor resolves thread titles through `~/.codex/session_index.jsonl`. A Codex desktop chat alone is not counted as a headless job. The scanner does not treat an open Codex spawn record as proof of live activity. Use the launcher for reliable attribution and exit codes.

## Antigravity

The CLI supports [headless mode](https://antigravity.google/docs/cli/headless/). Separately, the monitor checks the local desktop and CLI conversation summary databases under `~/.gemini/antigravity` and `~/.gemini/antigravity-cli` in read-only mode. A child must join an existing parent through a parent ID or supported spawner ID. The monitor ignores titles, previews and transcript bodies. It deduplicates matching conversation IDs across stores.

Native status is an estimate. A running child needs a recent timestamp (five minutes), a parent that is running or still reports active work, and no killed flag on either side. Antigravity CLI can mark a waiting parent idle while its child continues working. If the running child has an uninitialized timestamp, the monitor checks only the modification times of that child's database and write-ahead log. Long silent tasks can age out. Native rows show metadata timestamps, not verified process durations or exit codes. The monitor reads the past week, and does not delete the provider’s history. Missing or incompatible databases disable this part of discovery without blocking CLI detection.

When using the AgentLineage launcher with Antigravity's `--output-format stream-json`, the launcher forwards stdout and extracts the conversation ID and child IDs from structured events. It stores only IDs from those events. To attach a child to the originating launch, both provider IDs must match exactly one registered run. Other output modes still support grouping by the native Antigravity parent ID. Large events over 256 KiB are forwarded without parsing.

These local formats are version dependent. The tests include simulated hook events and SQLite fixtures for both parent and spawner relationships.
