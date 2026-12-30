# Usage tracking and notifications

[Automatic Claude refresh](#automatic-claude-refresh) · [Check each provider](#check-each-provider) · [Alerts](#alerts)

## Set up tracking

1. [Install AgentLineage](../README.md#install) on each Mac you monitor. Local usage tracking starts automatically. Daily activity counts work without the launcher. Install the launcher for automatic Claude quota checks.
2. [Install and sign in to your provider CLIs](setup.md). For quota checks, AgentLineage looks for `claude`, `codex` and `agy` in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`.
3. Open **Usage**. Allow the first scan to finish. To see another machine’s usage, [pair both Macs](fleet.md) and leave both apps running.
4. Expand each provider for daily activity and additional limits. The summary prioritizes the lowest remaining percentage among fresh readings.

On paired Macs, choose **Usage → All Macs** for the combined view. The selector also filters Background Agents and Macs. Choose one Mac to inspect its own records and quota sources. Click refresh on Usage to query the local providers again. Peers publish on their own schedule.

<img src="usage.png" width="390" alt="Remaining quota, reset times and activity disclosures">

## Automatic Claude refresh

Choose [Claude Desktop](#automatic-claude-desktop-readings) for readings without model prompts. The following setup applies to Claude Code. Desktop mode takes precedence when enabled.

Automatic checks start **off**. Once enabled, AgentLineage checks compatibility automatically after a Claude Code update. Existing users keep their refresh preference. You can always use the [manual check](#check-each-provider).

### Set up the checking Mac

1. Sign in to Claude Code with a subscription that provides a structured [usage report](https://code.claude.com/docs/en/agent-sdk/typescript#sdkusagereport). On a paired setup, use the Mac that initiates the SSH connection.
2. [Install the launcher](../README.md#set-up-the-launcher). Check the CLI version and the launcher link in Terminal.

   ```sh
   claude --version
   ls -l ~/.local/bin/agentlineage
   ```

   AgentLineage looks for `claude` in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`, in that order. If you have multiple installations, compare the version shown in Settings → Usage with your Terminal result.

3. In the menu app, open **Settings → Usage** and turn on **Automatically refresh Claude quota**. On two Macs sharing one subscription, enable this on both. Leave the initiating Mac awake with AgentLineage running.
4. Open **Usage** and select **All Macs** if paired. Look for the refresh status under Claude. The checking Mac shows the last check’s token status. The receiver shows the shared status, including when the checking Mac is using its cache only.

<img src="claude-compatibility.png" width="680" alt="Claude refresh and compatibility settings">

### Timing and sharing

AgentLineage runs Claude Code’s built-in `/usage` command in safe mode with tools disabled and session persistence off. It contacts the provider for subscription data. Background checks run about every five minutes. Opening Usage on either Mac can request an earlier check if two minutes have elapsed since the last attempt.

The receiving Mac does not take over when disconnected. Pausing sharing stops the exchange of snapshots. To stop local checks, turn off automatic refresh on the initiating Mac. The launcher keeps a local record of each check. AgentLineage excludes these records from agent counts and shared job history and discards the command output after validation.

### Recovering from a delayed response

If initialization times out before sending `/usage`, AgentLineage retries with increasing delays. If Claude sends a complete, verified zero-token report but keeps its output open, AgentLineage checks the received result at the timeout. A delayed cache write can complete verification on the next local read without sending another command.

When accounting is incomplete or reports model activity, AgentLineage stops automatic requests for that version. Both Macs continue to show new readings when Claude updates its local cache. **Cache only** identifies this state. A new reading does not clear the safety stop. For a fresh reading, run `/usage` on the checking Mac.

The status command reports a diagnostic category for new checks. Older failures may have no diagnostic. The app keeps no raw response.

### Automatic Claude Desktop readings

On the checking Mac, open **Settings → Usage** and enable **Read Claude Desktop limits automatically**. Use the same account in Claude Desktop and Claude Code. Keep one Claude Desktop window open in the background. AgentLineage checks every five minutes. It waits until Claude is in the background before opening a panel. If Usage is already open, it can read it directly. **Check Desktop now** requests a reading on demand.

On macOS 27.3 or later, open **System Settings → Privacy & Security → System & App Protection Override**. Add AgentLineage, choose **Choose Apps**, and set Claude Desktop to **Always** for unattended checks. Approve the macOS prompt with Touch ID or your password. Choose only Claude Desktop. **Ask First** can prevent scheduled checks. On older macOS versions, open **System Settings → Privacy & Security → Accessibility** and enable AgentLineage. The permission allows app control. You can turn off the feature and revoke the permission at any time.

AgentLineage briefly opens the usage panel to read displayed percentages and reset times. You can close **Claude Desktop → Settings → Usage**. If the chat has no usage button, AgentLineage uses the account menu on supported Max and Pro layouts, then closes the dashboard it opened. Expand **This week** to see additional limits such as Fable. The app can read a minimized window when macOS exposes its controls. It leaves hidden apps alone. If the dashboard is stale, AgentLineage uses its Refresh button and waits for a fresh timestamp. A missed check retries after 30 seconds. The monitoring Mac shares those values through the existing connection. The receiving Mac needs no Accessibility permission. Desktop mode skips Claude Code checks. If the panel is unavailable, the most recent reading ages normally. No chat messages or model requests are sent.

To verify a reading, open **Usage → All Macs** and look for **Claude Desktop · Automatic**. Compare the observation time after five minutes. On the checking Mac, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --desktop-refresh-status` for the last attempt and status. The receiving Mac gets the shared sample and does not run a second check.

### Import a Claude Desktop reading

Claude Desktop can show current plan limits while the Claude Code cache still contains an older reading. On the checking Mac, use the following command with the time you observed the limits, then each window name, percentage **used** and reset time. Use ISO 8601 timestamps with a time zone. This example uses sample values.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --import-claude-desktop \
  2027-01-01T12:00:00Z '5 hours' 20 2027-01-01T15:00:00Z \
  Weekly 30 2027-01-04T10:00:00Z
```

Use this only when both apps are signed into the same account. AgentLineage associates the reading with the active Claude Code account and labels it **Claude Desktop · Manual reading**. The import accepts readings from the last 15 minutes. The next scan shares it with paired Macs. A newer Claude Code cache replaces it. Manual readings cannot clear a safety stop or verify token accounting.

### When Claude Code updates

On the checking Mac, AgentLineage watches for a replaced executable while automatic refresh is enabled. Before sending `/usage`, it asks that same process for its version and built-in commands. It skips the command if the response is incompatible or the version was previously blocked. Every refresh must pass the accounting checks below.

Expand **Settings → Usage → Claude Code compatibility** on the checking Mac to see the latest result for each detected version. A safety stop pauses automatic checks for the affected version. Allow macOS notifications for AgentLineage to receive pause alerts. A different version is checked automatically, even after a pause. Temporary failures retry with increasing delays.

For example, after a successful update, **Settings → Usage** shows the current version followed by **Verified · 0 tokens · Every 5 min**. Older versions stay in the compatibility list. Returning to a previously blocked version keeps its automatic checks paused. The receiver only displays shared readings and does not need to verify its own installation.

### Verify the result

Run this on the checking Mac after the first refresh.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --claude-refresh-status
```

| Status | Meaning and next step |
| --- | --- |
| `verified` | Claude reported zero model turns, zero input, output and cache tokens, zero model API duration and zero cost. Both model usage records were empty and the local quota cache updated. |
| `none` | No completed check on this Mac. This is expected on a receiving Mac. Check **All Macs** for shared readings. |
| `unsupported` | Check the Claude Code installation, command support and structured usage report. Install a compatible version to resume. |
| `unavailable` | No usable fresh report. Check sign-in and connectivity. Retries back off from five minutes to one hour. |
| `unsafe` | The accounting check failed. Automatic checks stop. Use manual verification and investigate the CLI response. |

Validation happens after the command returns. It checks Claude’s reported usage and cannot reverse a charge if provider behavior changes. Readings older than 15 minutes stop triggering quota alerts.

## Check each provider

- **Claude Code** — For manual verification on the Mac that initiates SSH, run `/usage` inside a signed-in interactive session. Return to AgentLineage and click refresh. The app reads Claude’s local cache. If Claude says 90% used, the bar should show 10% remaining.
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

1. Open **Settings → Notifications → Notify when quota falls to** on the Mac where you want banners. Check any combination of **50%**, **25%** and **10%** remaining.
2. Choose **Allow** when macOS prompts you. If banners do not appear, open **System Settings → Notifications → AgentLineage**, turn on **Allow Notifications**, enable **Desktop** and choose a temporary banner style. Check Focus and screen sharing if banners are still hidden.
3. For CPU, memory pressure and connection alerts, open **Settings → Notifications**. [See health and connection rules](fleet.md#notifications).

[Configure health and connectivity notifications](fleet.md#notifications)

Each Mac has its own settings. On the first fresh reading at or below a threshold, the app sends the lowest threshold reached and marks all crossed levels for that window. It rearms when the reset time advances. Enable notifications on just one viewer if you prefer one banner per event.

## Privacy and verification

The app reads local JSONL records to extract accounting metadata. Paired snapshots include model names, aggregate counts, quota windows, remaining percentages, reset and sample times, and hashed account references. No transcript text, credentials or raw account IDs are included in the usage report. Account matching depends on provider identifiers. Antigravity’s current CLI response lacks a stable account ID, so its quota is device-specific.

On paired Macs, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --usage` to read the latest combined snapshot as JSON without launching a model. Treat this report as private.
