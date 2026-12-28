# Usage tracking and notifications

## Set up tracking

1. [Install AgentLineage](../README.md#install) on each Mac you monitor. Local usage tracking starts automatically. Daily activity counts work without the launcher. Install the launcher for automatic Claude quota checks.
2. [Install and sign in to your provider CLIs](setup.md). For quota checks, AgentLineage looks for `claude`, `codex` and `agy` in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`.
3. Open **Usage**. Allow the first scan to finish. To see another machine’s usage, [pair both Macs](fleet.md) and leave both apps running.
4. Compare the readings using the checks below.

On paired Macs, choose **Usage → All Macs** for the combined view. The selector also filters Agents and Macs. Choose one Mac to inspect its own records and quota sources. Click refresh on Usage to query the local providers again. Peers publish on their own schedule.

<img src="usage.png" width="390" alt="Sample quota windows, progress bars and daily model activity">

## Automatic Claude refresh in v0.4.1

1. Sign in to Claude Code with a subscription that exposes the structured [usage report](https://code.claude.com/docs/en/agent-sdk/typescript#sdkusagereport). This build has been validated with Claude Code **2.1.358**. Confirm the version with `claude --version`.
2. Check that [the launcher](../README.md#set-up-the-launcher) is installed at `~/.local/bin/agentlineage`. In **Settings**, turn on **Automatically refresh Claude quota**. New installations start with automatic checks off.
3. For two paired Macs sharing a subscription, enable the setting on both. The Mac with the outbound SSH alias performs the check. The other Mac receives the snapshot and can request an early refresh when you open Usage. Choose **All Macs** to see the shared reading. Keep the initiating Mac awake and AgentLineage running. A disconnected receiver does not start a second poller.

The app runs the built-in `/usage` command in safe mode with tools disabled and session persistence off. This contacts the provider for subscription data. The check runs about every five minutes. Opening Usage can refresh a reading after two minutes. Reopening it sooner does not trigger another check. Pausing sharing stops snapshot exchange. Disable automatic refresh on the initiating Mac to stop its local checks.

A verified check requires zero model turns, input, output and cache tokens, zero reported cost and API duration, empty model ledgers and a newly updated local quota cache. AgentLineage keeps the launcher record locally and excludes it from agent counts and shared job history. The command stream is discarded. Check the last result with `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --claude-refresh-status` on the initiating Mac. The receiving Mac can show zero local checks while displaying the shared quota.

Unavailable readings back off from five minutes to one hour. An untested Claude version pauses automatic quota commands. Nonzero model accounting stops further checks. The safeguard evaluates reported usage after execution. It cannot undo a charge if a provider changes behavior. If refresh pauses, use the manual check below. Readings older than 15 minutes stop triggering alerts.

## Check each provider

- **Claude Code** — For manual verification, run `/usage` inside a signed-in interactive session. Return to AgentLineage and click refresh. The app reads Claude’s local cache. If Claude says 90% used, the bar should show 10% remaining.
- **Codex** — Compare the same quota window and reset time in Codex. The app reads `account/rateLimits/read` from the local Codex app server. A single weekly window can cover several models.
- **Antigravity** — Run `agy usage --json` in Terminal and compare the remaining percentage and reset timestamp for each model group. If the CLI is missing on one Mac, select **All Macs** to include a paired Mac that has it.

## Reading the numbers

| Provider | Today | Quota source |
| --- | --- | --- |
| Claude | Unique assistant message IDs by model, with input, output, cache reads and cache writes | Claude Code’s cached usage screen, including available model-specific weekly limits. Use automatic refresh or run `/usage` in Claude Code. |
| Codex | Distinct successive token reports per log file, using the last request’s total at each change in cumulative tokens | The installed Codex app server’s account rate-limit response. Shared limits appear once per account and window. |
| Antigravity | Distinct conversations modified today in the desktop and CLI summary databases | The installed `agy usage --json` command. The current Gemini allowance covers a model group. No token count is inferred. |

Today starts at local midnight. The app checks visible session logs about once per minute, including interactive activity and subagents. It counts reported tokens including cache activity. Billing totals can differ, and the number of requests left depends on future work. Duplicating session logs between Macs can duplicate local activity. The combined view expects the same local midnight on both devices.

Codex and Antigravity refresh roughly every five minutes. Claude uses the latest provider cache, updated by automatic checks when enabled. The app labels readings older than 15 minutes as last seen, suppresses stale alerts and drops expired windows. Provider data formats can change. Missing readings are shown as unavailable.

## Alerts

1. Open **Settings → Notify when quota falls to** on the Mac where you want banners. Check any combination of **50%**, **25%** and **10%** remaining.
2. Choose **Allow** when macOS prompts you. If banners do not appear, open **System Settings → Notifications → AgentLineage**, turn on **Allow Notifications**, enable **Desktop** and choose a temporary banner style. Check Focus and screen sharing if banners are still hidden.
3. For CPU, memory pressure and connection alerts, open **Settings → Notifications on this Mac**. [See health and connection rules](fleet.md#notifications).

<img src="settings.png" width="390" alt="Example notification settings with all three quota thresholds enabled">

Each Mac has its own settings. On the first fresh reading at or below a threshold, the app sends the lowest threshold reached and marks all crossed levels for that window. It rearms when the reset time advances. Enable notifications on just one viewer if you prefer one banner per event.

## Privacy and verification

The app reads local JSONL records to extract accounting metadata. Paired snapshots include model names, aggregate counts, quota windows, remaining percentages, reset and sample times, and hashed account references. No transcript text, credentials or raw account IDs are included in the usage report. Account matching depends on provider identifiers. Antigravity’s current CLI response lacks a stable account ID, so its quota is device-specific.

On paired Macs, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --usage` to read the latest combined snapshot as JSON without launching a model. Treat this report as private.
