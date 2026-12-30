#!/bin/bash
set -euo pipefail
root="${1:?Pass an isolated fixture directory}"
for mode in upgrade rollback;do
  dir="$root/$mode"
  ditto --noextattr "$dir/AgentLineage.app" "$dir/baseline.app"
  open -n -g "$dir/AgentLineage.app"
  for i in {1..50};do
    if grep -qE 'Installed|restored|failed|unavailable' "$dir/Updates/status" 2>/dev/null;then break;fi
    sleep 1
  done
  cat "$dir/Updates/status";echo
  sleep 2
  result=$(plutil -extract CFBundleShortVersionString raw "$dir/AgentLineage.app/Contents/Info.plist")
  codesign --verify --strict --deep "$dir/AgentLineage.app"
  if [[ "$mode" == upgrade ]];then
    grep -q Installed "$dir/Updates/status"
    ditto --noextattr "$dir"/Updates/[A-F0-9]*/AgentLineage.backup "$dir/restored.app"
    codesign --verify --strict --deep "$dir/restored.app"
    diff -qr "$dir/restored.app" "$dir/baseline.app"
    test "$result" = 0.5.1
    grep -q '0.5.1' "$dir/Updates/running"
    test "$(plutil -extract CFBundleShortVersionString raw "$dir"/Updates/[A-F0-9]*/AgentLineage.backup/Contents/Info.plist)" = 0.5.0
  else
    grep -q restored "$dir/Updates/status"
    test "$result" = 0.5.0
    diff -qr "$dir/AgentLineage.app" "$dir/baseline.app"
  fi
  echo "PASS $mode · $result"
done
