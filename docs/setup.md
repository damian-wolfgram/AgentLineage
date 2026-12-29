# Provider setup and verification

[Install AgentLineage and its launcher](../README.md#install) first. Each provider works independently. The checks below send small requests to the selected provider and can consume usage. Monitoring uses read-only quota checks. The local test suite makes no model calls. [Set up usage tracking and notifications](usage.md).

## Claude Code

[Automatic quota refresh](usage.md#automatic-claude-refresh) is independent of the optional subagent hooks below. Install Claude Code and the AgentLineage launcher on the checking Mac. Starting in v0.4.2, the app automatically checks compatibility when Claude Code changes. [Check the result by version](usage.md#when-claude-code-updates).

1. Follow the [Claude Code setup guide](https://code.claude.com/docs/en/setup), sign in and confirm `claude --version` works.
2. Open AgentLineage **Settings → Integrations → Copy hook configuration**, or open [the same JSON here](../Integrations/claude-hooks.json).
3. Back up `~/.claude/settings.json` if it exists. For a new file, paste the full JSON. For an existing file, merge the `SubagentStart` and `SubagentStop` entries into its top-level `hooks` object. Append to existing event arrays and keep other settings. Add each AgentLineage entry once.
4. Start a new Claude session. Check `/hooks` for both events and review the commands before enabling them. See [Claude’s hook reference](https://code.claude.com/docs/en/hooks).

To check internal subagents, run this from an empty test directory.

```sh
~/.local/bin/agentlineage "Claude parent" -- -p --tools Agent --allowedTools Agent \
  --agents '{"lineage-check":{"description":"Run the arithmetic check","prompt":"Use no tools. Complete the arithmetic task.","tools":[]}}' \
  "Use one lineage-check subagent to list the squares of 1 through 80. Wait for it and report the final square."
```

Look for **lineage-check** under **Claude parent**. When the subagent stops, it moves to History. A short job can finish before you open the menu. If only the parent appears, check whether Claude actually delegated, then verify both hooks and the launcher path. Remove only the AgentLineage entries to turn hook tracking off.

## Codex

1. Install and sign in to the [Codex CLI](https://github.com/openai/codex#installation). Confirm `codex --version` works.
2. In a trusted Git repository, run the command below to check ordinary headless discovery and the launcher.

```sh
~/.local/bin/agentlineage --provider codex "Codex check" -- exec --sandbox read-only "Without using tools, reply only with OK."
```

3. To track jobs launched **by** Codex, add the following instruction to `~/.codex/AGENTS.md`. Start a new conversation or ask an existing session to reread that file.

> For authorized local headless launches, use `~/.local/bin/agentlineage --provider PROVIDER "Short task label" -- ARGS`. Replace PROVIDER with claude, codex or agy. Pass the normal CLI arguments after the separator. Preserve the inherited CODEX_THREAD_ID, working directory, permissions, stdin and output handling. Use a non-sensitive label of at most 120 characters. Never repeat a job solely to register it.

4. Ask that conversation to launch one authorized headless task using the wrapper. Expand its row to verify the captured thread ID. The title comes from the local Codex index and may take time to appear.

A plain Terminal shell usually has no Codex conversation ID. Leave it unset in that case. A desktop chat by itself does not count as a headless job.

## Antigravity

1. Follow the [Antigravity CLI setup guide](https://antigravity.google/docs/getting-started/?app=antigravity&tab=cli), sign in and confirm `agy --version` works.
2. Run the following from an empty test directory. Keep `--output-format stream-json` before `-p` so the prompt reaches the correct flag.

```sh
~/.local/bin/agentlineage --provider agy "Antigravity parent" -- \
  --output-format stream-json --mode plan -p \
  "Use invoke_subagent once with a general-purpose subagent. Ask it to list the squares of 1 through 80 without tools. Wait for its result and report the final square."
```

3. Check Live or History for the child, often labeled **self**. The expanded row should show the parent label and a matched CLI event. Keep the event stream private because it can include prompt text.

No Claude hooks are needed for Antigravity. The monitor matches the native parent and child IDs to the launcher’s structured events. Other output modes can still show native relationships, but may lack the launcher label. If no child appears, confirm the CLI emitted a subagent event and that its local summaries are available. See [tracking limits](tracking.md#antigravity).

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Provider CLI not found | Run `command -v claude`, `command -v codex` or `command -v agy` in the launching shell. The launcher searches absolute PATH entries and `~/.local/bin`. |
| Task finished before it appeared | Look in History. Use the launcher for short jobs. |
| Unknown or inferred origin | Start the job from the intended conversation and preserve its ID. Avoid assigning an ID based on the working directory. |
| Wrong jobs visible | Clear the provider, project and conversation filters, then check Live and History separately. |
