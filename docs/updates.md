# Updating AgentLineage

## Set up each Mac

Install the Apple silicon app in `~/Applications/AgentLineage.app` on macOS 14 or later. Versions before 0.5.0 need one manual upgrade. Quit only the menu app, replace the bundle and reopen it. Existing launcher links can stay in place. The launcher runs independently of the monitor.

Open **Settings → Updates**. From v0.7.1, fresh installs check automatically. Existing settings are preserved. Automatic installation and notifications start off. Enable checking to unlock automatic installation.

<img src="update-settings.png" alt="Updates settings showing both switches enabled, the current version and the time of the last check" width="680">

- **Automatically check for updates** checks the latest stable GitHub release about every six hours while the app runs. An overdue check runs after wake. Failed scheduled checks retry after 30 minutes.
- **Automatically install updates** downloads and verifies a newer signed release, then restarts the menu app. Disable this switch to review updates first.
- **Notify me when an update is available** requests macOS notification permission. It announces a verified update at most once per build on this Mac. With automatic checks off, use a manual check.
- A blue arrow in the menu bar and a banner above the tabs identify an available update on this Mac. **Install now** requests an immediate install and skips the paired delay. An active quota check finishes first.
- **Check for Updates Now** starts a check immediately. When automatic installation is off, select **Install** to apply an available update.

The section shows the running version, last successful check and status. For a read-only status check in Terminal, run the following command.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --update-status
```

Starting with v0.5.1, the command shows the last successful check and next scheduled check or retry in UTC. It also reports when automatic checks are off or a check is due. The scheduled time refers to checking GitHub. Installation timing depends on your settings, connectivity and paired Mac delay.

## Read update status in Macs

1. Install v0.5.2 or later on each Mac. To see other machines, [pair them over Tailscale](fleet.md) and leave sharing enabled. A single Mac can show its own status without pairing.
2. Open **Macs**. Choose **All Macs** to compare machines or select one by name. Read the version under each Mac’s health readings. A second version beside the status identifies the update being offered.
3. Expand the version row. Check **Last checked** for the last successful GitHub check. **Next check** tells you when that Mac will look for another release. **Install after** is the earliest installation time for a release already found. The tab uses the viewing Mac’s local time zone.

<img src="macs.png" alt="Sample Macs tab showing one up-to-date Mac and a second Mac with a scheduled update" width="390">

*Example with sample data. The version beside Scheduled illustrates a future update.*

To request a fresh check, open **Settings → Updates → Check for Updates Now** on the Mac you want to check. Each Mac manages its own updates. Viewing a peer’s status does not trigger a remote installation.

| Status | Meaning |
| --- | --- |
| Not checked | No successful check has been recorded. |
| Checking | The Mac is contacting GitHub. |
| Up to date | The last check found no newer release. |
| Available | The listed version needs manual installation from Settings on that Mac. |
| Scheduled | **Install after** is the earliest time the receiving Mac can start coordinating installation. |
| Install pending | The update is queued. Coordination or a quota check may delay it. |
| Updating | The Mac is downloading, verifying or starting the replacement. |
| Update error | The check or download failed. The retry time appears if automatic checks are on. |
| Blocked | The updater has blocked that build after a failed installation. |
| Last known | The Mac is offline. The last reported version and check are historical. |

If a peer shows jobs and health but no update details, check its installed version. Older releases can still share jobs and health. When a Mac goes offline, the viewer hides its schedule until fresh data arrives.

### Check paired Macs in Terminal

On v0.5.3 or later, use the following read-only command on an actively paired Mac.

```sh
~/Applications/AgentLineage.app/Contents/MacOS/AgentLineage --fleet-updates
```

It prints the last shared state for each Mac with UTC timestamps. A scheduled update includes the earliest install time. A pending update is waiting to install. Offline entries omit schedules. This command does not contact GitHub or trigger installation.

## On paired Macs

Each Mac checks GitHub directly. When updates are automatic, the receiving Mac waits 15 minutes from first discovering the release. Paired monitors announce their intent to install for at least 12 seconds and defer to a peer already updating. Simultaneous announcements use the device IDs to decide which goes first. Coordination is best effort while disconnected. A manual installation skips the paired delay. The snapshot includes an intent timestamp and a display-only summary of the running version, target version, status and update times. No GitHub token or remote installation command is required.

## Automatic rollback

AgentLineage checks a signed manifest with the public key embedded in the app. It requires a newer three-part version and build number, checks archive size and SHA-256 before extraction, then checks the app signature, bundle identity, version, build, launcher and update key.

The old monitor keeps running during the atomic swap. The replacement must initialize the menu, validate the installed bundle and scan local jobs before acknowledging startup. The old monitor waits about 20 seconds for this signal. If it fails this check, the old process swaps the original back and records the failed build to avoid retrying it. Wait for a newer build or reinstall manually. This startup check does not cover crashes after handoff, an interrupted disk write or power loss. A failed filesystem restore requires manual recovery.

## Launch recovery

Launch `~/Applications/AgentLineage.app`. Starting with v0.7.1, a stale copy opened elsewhere defers to a newer installed build after verifying its bundle identity, update key and code signature. Command-line tools and update trials keep their normal behavior. Copies from earlier releases cannot redirect themselves. If one is already running, quit only its menu app and open the installed copy directly.

## Manual recovery

If the new version crashes after startup or the app reports a failed restore, use the backup from the last successful automatic installation. A first-time manual installation does not create this backup.

1. Quit the AgentLineage menu app if it is running. Leave the agents and their launchers running.
2. In Finder, press **Shift-Command-G** and enter `~/Library/Application Support/AgentLineage/Updates/`. After a successful update, v0.7.1 and later keep the old bundle as `AgentLineage.backup`. Completed older backups are renamed when the installed monitor starts. Copy the backup to a temporary folder and rename the copy to `AgentLineage.app`. Leave the original backup in place.
3. Select the temporary copy and press **Command-I** to check its version. In Terminal, type `codesign --verify --deep --strict --verbose=2` followed by a space, drag the saved app into Terminal and press Return. Use only a known backup that passes verification. If none is available, download a prior version from [GitHub Releases](https://github.com/damian-wolfgram/AgentLineage/releases).
4. Copy the entire saved app into `~/Applications` and choose **Replace**. Keep the original backup. Reopen AgentLineage and turn off **Automatically install updates** until a newer build is available.
5. Confirm the restored version in **Settings → Updates** and check **Background Agents** and **Macs** for current readings.

Update signatures are separate from Apple notarization. The app is ad hoc signed and has no Apple notarization.

## Release maintainer

1. Increase both version numbers in Info.plist. Keep the same bundle ID and public key. Run `./test.sh` and `Tests/update-lab.sh` on a logged-in Mac. The latter uses disposable app identities, a local feed and a temporary in-memory key, with live monitoring disabled. It tests a successful replacement and a failed start. The fixture versions are synthetic.
2. Build with `./build.sh`. From the repository root, package and sign with the verified [Sparkle tools](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1). The signing script uses the existing login Keychain account `local.agentlineage.monitor.updates` and checks the public key before signing. Protect access to this key. Losing it requires a manual upgrade to establish a new key.

```sh
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
zip="AgentLineage-$version-macOS-arm64.zip"
ditto -ck --norsrc --noextattr --keepParent build/AgentLineage.app "$zip"
SPARKLE_BIN=/path/to/Sparkle/bin Tools/sign-release.sh "$zip"
```

3. For an approved release, attach the ZIP, `AgentLineage-update.json` and `SHA256SUMS.txt` to the same draft GitHub release. Use a tag matching the version with a leading `v`. Verify all assets before marking the release latest. Changing the archive requires a new signature.
