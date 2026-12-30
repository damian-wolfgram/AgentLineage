# Monitor paired Macs

[Install AgentLineage v0.7.3](../README.md#install) under `~/Applications` on both Macs. Leave both menu apps running. Each Mac scans its own jobs. Failed connections retry after 5, 10, 20, 40, 80, 160 and then 300 seconds per peer. A successful exchange resets the delay. A single SSH connection over Tailscale exchanges both snapshots about every five seconds. Pairing is optional. [Configure automatic updates on both Macs](updates.md#on-paired-macs). There is no AgentLineage listener or cloud account.

## Pair two Macs

Use two trusted accounts with existing SSH access over Tailscale. The initiating Mac needs a working SSH alias for the other Mac with a verified host key and noninteractive authentication. AgentLineage uses the existing SSH account and its permissions. It does not install keys or enable Remote Login.

Connect both Macs to the same Tailscale network. Find each Mac’s Tailscale IPv4 address in the Tailscale app. In this example Laptop initiates the connection to Studio. Only Laptop needs an SSH alias. Adapt the following entry in Laptop’s `~/.ssh/config` to your existing verified connection. Use the short account name on Studio for `User`.

```sshconfig
Host studio
    HostName 100.100.10.2
    User studio_user
```

1. Confirm that `ssh -o BatchMode=yes -o StrictHostKeyChecking=yes studio 'echo "$SSH_CONNECTION"'` works on the initiating Mac. Replace `studio` with your SSH alias. The first and third values must be the two Macs’ Tailscale IPv4 addresses. Use an alias that connects directly without a jump host, remote command or proxy.
2. On each Mac run `mkdir -m 700 -p "$HOME/Library/Application Support/AgentLineage/Fleet"`. In that directory create `pairing.json` with the matching example below. Replace both sample addresses, names and the SSH alias. Keep IDs consistent on both Macs. Use only letters, numbers, hyphens and underscores in IDs and aliases, starting with a letter or number.
3. Restart the two menu apps. Check **Macs → All Macs** on each or run `~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --fleet`. Look for two fresh readings. Additional peers can be added to the array. Configure one initiator per pair. Snapshots only cover direct peers.

### Initiating Mac

```json
{
  "local": {"id":"laptop","name":"Laptop","ip":"100.100.10.1"},
  "peers": [{"id":"studio","name":"Studio","ip":"100.100.10.2","alias":"studio"}]
}
```

### Receiving Mac

```json
{
  "local": {"id":"studio","name":"Studio","ip":"100.100.10.2"},
  "peers": [{"id":"laptop","name":"Laptop","ip":"100.100.10.1"}]
}
```

## Computer names

With v0.7.3 installed, change the computer name in **System Settings → General → About → Name**. The local menu reads the name on its regular refresh. Online peers receive it in the next snapshot over SSH, normally within ten seconds. Update both Macs for two-way name changes. A rename leaves pairing IDs, Tailscale addresses, SSH aliases and job history intact.

The name can contain personal information. Set `"followComputerName": false` inside the `local` object in pairing.json and restart that menu app to keep its configured label and omit its computer name from outgoing snapshots. Set the same option on an individual peer entry to pin its display label on this Mac. The configured `name` is still required as a fallback for missing names and older peers. Offline peers can show the last received name.

## Verify the connection

On each Mac, run the following checks after saving the files and reopening the menu apps.

```sh
plutil -lint "$HOME/Library/Application Support/AgentLineage/Fleet/pairing.json"
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --fleet
```

Expect **Sharing** and two **Online** rows with recent ages. If the app says **Not paired**, check the filename, JSON syntax, distinct IDs and Tailscale IPs. If you see **Pending**, verify the SSH command above, the installation path on the receiving Mac and the sharing toggle on both Macs. **Unresolved** means the viewing Mac lacks a local Codex title for that ID.

## Shared Claude quota

For two Macs on the same Claude subscription, [enable automatic refresh](usage.md#automatic-claude-refresh) on both. The initiating Mac runs the quota command and the receiving Mac displays its result in **Usage → All Macs**. If the initiating Mac goes offline, the receiver waits for it to reconnect.

## What appears

The menu reports the combined live count, highest CPU percentage and most severe known memory pressure among online Macs. Those peaks can come from different Macs. The machine selector filters the panel. After 16 seconds without fresh data, a peer's jobs leave the live count. Check both clocks, the pairing file, Tailscale, SSH and sharing settings if a Mac stays offline. The app retries automatically.

Open **Macs → All Macs** to compare [versions and update status](updates.md#read-update-status-in-macs). Both Macs must run v0.5.2 or later to exchange these details.

Each snapshot includes [usage summaries and hashed account references](usage.md#privacy-and-verification), health samples including [temperatures, memory, uptime and optional top apps](resources.md), active jobs and up to 200 recent finished jobs. Shared fields include provider, launcher label, project basename, process and session IDs, parent references, timing and status. Use non-sensitive labels and folder names. Prompts, responses, report paths, absolute working paths and Codex titles stay local. The viewer resolves Codex IDs against its own index and shows a short ID when the title is unavailable. Remote rows cannot open local folders or reports.

**Settings → Sharing → Share with paired Macs over Tailscale** pauses or resumes exchange on that Mac. The last snapshots remain in the Fleet folder. To unpair, quit the menu apps, remove the matching entries on both sides and delete the corresponding cached snapshots. Remove the entire Fleet directory to discard all pairings and snapshot data. This leaves the local Runs directory intact.

## Notifications

[Set up remaining-quota alerts](usage.md#alerts) separately from these system alerts.

Open **Settings → Notifications** and allow notifications when macOS prompts you. Each option is off initially. Enable alerts on one viewer if you want to avoid duplicate notifications across Macs.

| Alert | When it fires | When it can fire again |
| --- | --- | --- |
| Sustained CPU usage | Choose 70–100% in five-point steps for 15, 30, 60, 120 or 300 seconds. The default is 90% for 60 seconds. | CPU drops at least five percentage points below the threshold. |
| Critical memory pressure | macOS reports Critical. | Pressure returns to Warning or Normal. |
| Connectivity | A paired Mac has been offline for 30 seconds after its readings expire. | A recovery notification follows when it returns. |

If alerts are enabled but silent, check **System Settings → Notifications → AgentLineage** on the viewing Mac.
