#!/bin/bash
# Chạy một thư viện trong SpringBoard của giả lập iPhone X iOS 16.4, chụp ảnh khi có yêu cầu.
set -u
lib=$1; out=$2; giay=${3:-240}
mkdir -p "$out"
rt=$(xcrun simctl list runtimes | grep 'iOS 16' | grep -o 'com.apple.*' | tail -1)
id=$(xcrun simctl create X com.apple.CoreSimulator.SimDeviceType.iPhone-X "$rt")
xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b | tail -1; sleep 5
xcrun simctl spawn "$id" launchctl setenv PROBE_OUT "$out"
xcrun simctl spawn "$id" launchctl setenv DYLD_INSERT_LIBRARIES "$lib"
xcrun simctl spawn "$id" launchctl kill SIGKILL system/com.apple.SpringBoard || xcrun simctl spawn "$id" launchctl stop com.apple.SpringBoard
het=$((SECONDS+giay))
while [ $SECONDS -lt $het ] && [ ! -e "$out/xong" ]; do
  for r in "$out"/*.req; do [ -e "$r" ] || continue; xcrun simctl io "$id" screenshot "${r%.req}.png" >/dev/null 2>&1; rm -f "$r"; done
  sleep 0.2
done
cp ~/Library/Logs/DiagnosticReports/SpringBoard* "$out/" 2>/dev/null
cat "$out/log.txt"
