#!/bin/bash
# Lets the simulator drive across Denver and checks that the app notices, records and saves the journey.
# Usage: scripts/drive.sh <simulator id>, after a build with `-derivedDataPath build`.
set -euo pipefail
sim="$1"; id=com.krishnasathvik.milebook
mkdir -p /tmp/milebook-test; touch /tmp/milebook-test/drive
xcrun simctl install "$sim" build/Build/Products/Debug-iphonesimulator/Milebook.app
xcrun simctl privacy "$sim" grant location-always $id
xcrun simctl privacy "$sim" grant motion $id || true
xcrun simctl location "$sim" set 39.7392,-104.9903
(sleep 75; xcrun simctl location "$sim" start --speed=18 --interval=1 39.7392,-104.9903 39.7475,-104.9903 39.7475,-104.9730 39.7560,-104.9730 39.7560,-104.9410 39.7690,-104.9410) &
xcodebuild test-without-building -project Milebook.xcodeproj -scheme Milebook -destination "id=$sim" -derivedDataPath build \
  -only-testing:MilebookUITests/DriveTests 2>&1 | grep -E "Test Case|error|RECORDED|Executed" | tail -30
