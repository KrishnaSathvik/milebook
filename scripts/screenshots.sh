#!/bin/bash
# Opens the built app in the iPhone simulator and takes a picture of each screen, light and dark.
# Usage: scripts/screenshots.sh <path to Milebook.app> <output folder> <simulator id>
set -euo pipefail
app="$1"; out="$2"; sim="$3"; id=com.krishnasathvik.milebook
mkdir -p "$out"
xcrun simctl install "$sim" "$app"
xcrun simctl status_bar "$sim" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName ""

shot() { # name, light or dark, seconds to wait, launch arguments
  local name="$1" look="$2" wait="$3"; shift 3
  xcrun simctl ui "$sim" appearance "$look"
  xcrun simctl terminate "$sim" $id 2>/dev/null || true
  xcrun simctl launch "$sim" $id -mbReset YES "$@" >/dev/null
  sleep "$wait"
  xcrun simctl io "$sim" screenshot "$out/$name.png" >/dev/null 2>&1
}
mine=(-mbStarted YES -mbExample YES -mbHideExampleNote YES)
shot warmup light 25 "${mine[@]}" -mbOpen trip
rm "$out/warmup.png"
for look in light dark; do
  shot "welcome-$look" $look 4
  shot "home-empty-$look" $look 4 -mbStarted YES
  shot "home-$look" $look 4 "${mine[@]}"
  shot "home-example-$look" $look 4 -mbStarted YES -mbExample YES
  shot "trip-$look" $look 9 "${mine[@]}" -mbOpen trip
  shot "journey-$look" $look 12 "${mine[@]}" -mbOpen journey
done
shot play-light light 7 "${mine[@]}" -mbOpen play
shot map-light light 9 "${mine[@]}" -mbOpen map
shot timeline-light light 4 "${mine[@]}" -mbOpen timeline
shot insights-light light 4 "${mine[@]}" -mbOpen insights
shot countries-light light 4 "${mine[@]}" -mbOpen countries
shot timeline-empty-light light 4 -mbStarted YES -mbOpen timeline
xcrun simctl ui "$sim" content_size accessibility-extra-large
shot home-large-text light 5 "${mine[@]}"
shot trip-large-text light 9 "${mine[@]}" -mbOpen trip
shot home-empty-large-text light 4 -mbStarted YES
xcrun simctl ui "$sim" content_size large
