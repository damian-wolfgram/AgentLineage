#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-$PWD/build/AgentLineage.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp Integrations/claude-hooks.json "$app/Contents/Resources/"
flags=(-module-cache-path "${SWIFT_CACHE:-$TMPDIR/agentlineage-cache}" -target "$(uname -m)-apple-macos14.0")
swiftc "${flags[@]}" Sources/Core.swift Sources/Discovery.swift Launcher/main.swift -o "$app/Contents/Resources/agentlineage"
swiftc "${flags[@]}" Sources/*.swift -o "$app/Contents/MacOS/AgentLineage"
if test -f AgentLineage.icns; then cp AgentLineage.icns "$app/Contents/Resources/"; fi
codesign --force --sign - "$app"
codesign --verify --strict "$app"
