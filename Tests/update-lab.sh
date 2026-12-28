#!/bin/bash
# Uses a disposable identity, a private fixture feed and an ephemeral signing key.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(mktemp -d /private/tmp/ALUpdate.XXXXXXXX)"
echo "$root"
cache="${SWIFT_CACHE:-$root/cache}"
export SWIFT_MODULECACHE_PATH="$cache"
mkdir -p "$root/base/AgentLineage.app/Contents/"{Resources,MacOS}
app="$root/base/AgentLineage.app"
cp -X Info.plist "$app/Contents/"
cp -X /usr/bin/true "$app/Contents/Resources/agentlineage"
swiftc -module-cache-path "$cache" -target "$(uname -m)-apple-macos14.0" -D UPDATE_LAB Sources/*.swift -o "$app/Contents/MacOS/AgentLineage"
swift -module-cache-path "$cache" Tests/Fixture.swift "$root"
if [[ "${PREPARE_ONLY:-0}" == 0 ]];then
  Tests/run-fixtures.sh "$root"
fi
