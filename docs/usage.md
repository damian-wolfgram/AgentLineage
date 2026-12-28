# Usage in AgentLineage v0.4

Choose **Usage → All Macs** for the combined view. The selector also filters Agents and Macs. Choose one Mac to inspect its own records and quota sources. Click refresh on Usage to query the local providers again. Peers publish on their own schedule.

## Reading the numbers

| Provider | Today | Quota source |
| --- | --- | --- |
| Claude | Unique assistant message IDs by model, with input, output, cache reads and cache writes | Claude Code’s cached usage screen, including available model-specific weekly limits. Run `/usage` in a signed-in interactive Claude Code session to update it. |
| Codex | Distinct successive token reports per log file, using the last request’s total at each change in cumulative tokens | The installed Codex app server’s account rate-limit response. Shared limits appear once per account and window. |
| Antigravity | Distinct conversations modified today in the desktop and CLI summary databases | The installed `agy usage --json` command. The current Gemini allowance covers a model group. No token count is inferred. |

Today starts at local midnight. The app checks visible session logs about once per minute, including interactive activity and subagents. It counts reported tokens including cache activity. The counts are not billing totals or estimates of requests left. Duplicating session logs between Macs can duplicate local activity. The combined view expects the same local midnight on both devices.

Codex and Antigravity refresh roughly every five minutes. Claude depends on the latest provider cache and may need a manual refresh. The app labels readings older than 15 minutes as last seen, suppresses stale alerts and drops expired windows. Provider data formats can change. Missing readings are shown as unavailable.

## Alerts

Choose **Settings → Notify when quota falls to**. Each Mac can enable 50%, 25% and 10% independently. On the first fresh reading at or below a threshold, the app sends the lowest threshold reached and marks all crossed levels for that window. It rearms when the reset time advances. Enable notifications on just one viewer if you prefer one banner per event.

## Privacy and verification

The app reads local JSONL records to extract accounting metadata. Paired snapshots include model names, aggregate counts, quota windows, remaining percentages, reset and sample times, and hashed account references. No transcript text, credentials or raw account IDs are included in the usage report. Account matching depends on provider identifiers. Antigravity’s current CLI response lacks a stable account ID, so its quota is device-specific.

On paired Macs, run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --usage` to read the latest combined snapshot as JSON without launching a model. Treat this report as private.
