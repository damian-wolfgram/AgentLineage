#!/bin/bash
set -eu
cd "$(dirname "$0")"
t=$(mktemp -d)
trap 'rm -f "$t/tests"; rmdir "$t"' EXIT
swiftc -module-cache-path "${SWIFT_CACHE:-$TMPDIR/agentlineage-cache}" Sources/Core.swift Sources/Discovery.swift Sources/Health.swift Sources/Resources.swift Sources/Temperatures.swift Sources/Fleet.swift Sources/Usage.swift Sources/DesktopLimits.swift Sources/ClaudeRefresh.swift Sources/UpdateKit.swift Tests/main.swift -o "$t/tests"
"$t/tests"
