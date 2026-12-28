# Contributing to AgentLineage

For a bug report, include your macOS version and the versions of the affected provider CLIs, whether you used the launcher, what you expected and what you saw. Replace real task labels, paths, thread IDs and screenshots with examples. Never attach a session file, transcript, shell environment or an entire Runs directory.

For changes, run `./test.sh` and `./build.sh` on macOS. Tests use temporary records and require no provider requests. Include a regression test for changes to process discovery or attribution. For UI changes, check light and dark appearance, an empty list, long titles and an expanded row.

Keep the monitor read-only with respect to running jobs. Preserve stdin, stdout, stderr and exit status in the launcher. A missing or ambiguous thread ID must remain distinguishable from a captured ID.

The launcher is in `Launcher/main.swift`. Process checks and data storage live in `Sources/Core.swift` and `Sources/Discovery.swift`. The menu bar entry point and panel are in `Sources/main.swift` and `Sources/Panel.swift`.
