#!/bin/bash
# Usage: SPARKLE_BIN=/path/to/Sparkle/bin Tools/sign-release.sh /path/to/AgentLineage-0.5.0-macOS-arm64.zip
set -euo pipefail
: "${SPARKLE_BIN:?Set SPARKLE_BIN to the verified Sparkle bin directory}"
source="$(cd "$(dirname "$0")/.." && pwd)"
zip="${1:?Pass the release ZIP path}"
out="$(dirname "$zip")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
ditto -xk "$zip" "$tmp"
app="$tmp/AgentLineage.app"
codesign --verify --deep --strict "$app"
test "$(lipo -archs "$app/Contents/MacOS/AgentLineage")" = arm64
account=local.agentlineage.monitor.updates
key="$("$SPARKLE_BIN/generate_keys" --account "$account" -p)"
for field in CFBundleIdentifier CFBundleVersion CFBundleShortVersionString SUPublicEDKey;do
  test "$(plutil -extract "$field" raw "$app/Contents/Info.plist")" = "$(plutil -extract "$field" raw "$source/Info.plist")"
done
test "$key" = "$(plutil -extract SUPublicEDKey raw "$source/Info.plist")"
version="$(plutil -extract CFBundleShortVersionString raw "$source/Info.plist")"
build="$(plutil -extract CFBundleVersion raw "$source/Info.plist")"
test "$(basename "$zip")" = "AgentLineage-$version-macOS-arm64.zip"
(cd "$out" && shasum -a 256 "$(basename "$zip")") > "$tmp/SHA256SUMS.txt"
printf '{"version":"%s","build":%s,"size":%s,"sha256":"%s"}' "$version" "$build" "$(stat -f %z "$zip")" "$(cut -d' ' -f1 "$tmp/SHA256SUMS.txt")" > "$tmp/payload.bin"
sig="$("$SPARKLE_BIN/sign_update" --account "$account" -p "$tmp/payload.bin")"
printf '{"payload":"%s","signature":"%s"}\n' "$(base64 -i "$tmp/payload.bin")" "$sig" > "$tmp/AgentLineage-update.json"
swift -module-cache-path "${SWIFT_CACHE:-$tmp/cache}" "$source/Tools/verify-release.swift" "$tmp/AgentLineage-update.json" "$key" "$zip"
cp "$tmp/AgentLineage-update.json" "$tmp/SHA256SUMS.txt" "$out/"
