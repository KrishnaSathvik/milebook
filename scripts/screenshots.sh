#!/bin/bash
# Opens the built app in the iPhone simulator and takes a picture of each screen, light and dark.
# Usage: scripts/screenshots.sh <path to Milebook.app> <output folder> <simulator id> [part of a name]
# With LOOK=light or LOOK=dark only those are taken, so that two simulators can share the work.
set -euo pipefail
app="$1"; out="$2"; sim="$3"; only="${4:-}"; id=com.krishnasathvik.milebook
mkdir -p "$out"
xcrun simctl install "$sim" "$app"
xcrun simctl status_bar "$sim" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName ""

shot() { # name, light or dark, seconds to wait, launch arguments
  local name="$1" look="$2" wait="$3"; shift 3
  if [[ -n "$only" && "$name" != warmup && ! "$name" =~ $only ]]; then return; fi
  if [[ -n "${LOOK:-}" && "$name" != warmup && "$look" != "$LOOK" ]]; then return; fi
  xcrun simctl ui "$sim" appearance "$look"
  xcrun simctl terminate "$sim" $id 2>/dev/null || true
  xcrun simctl launch "$sim" $id -mbReset YES -AppleLanguages "(en-US)" -AppleLocale en_US "$@" >/dev/null
  # The older Macs need much longer to draw.
  [[ $(uname -m) = arm64 ]] || wait=$((wait * 3))
  sleep "$wait"
  # A slow Mac may not have drawn the screen yet: an empty one makes a very small file. A page with only words is small too, but it stays the same.
  local tries=0 size=0 before=-1
  while xcrun simctl io "$sim" screenshot "$out/$name.png" >/dev/null 2>&1; size=$(stat -f %z "$out/$name.png" 2>/dev/null || echo 0); (( tries++ < 12 && size < 130000 && (size < 60000 || size != before || tries < 7) )); do before=$size; sleep 4; done
}
# The design was drawn for November, before the recap shows up on Insights.
new=(-mbStarted YES -mbToday 2026-11-20)
mine=("${new[@]}" -mbExample YES -mbHideExampleNote YES)
shot warmup light 25 "${mine[@]}" -mbOpen trip
rm -f "$out/warmup.png"
# name, seconds, what to open
plain="home 4 home
map 8 map
insights 4 insights
trips 5 trips
trip 9 trip
journey 11 journey
replay-trip 9 replaytrip
flight 7 flight
alltime 4 alltime
activity 4 activity
passport 4 passport
states 5 states
state 6 state
countries 4 countries
country 5 country
cities 4 cities
parks 4 parks
park 5 park
airports 4 airports
airport 5 airport
milestones 4 milestones
review 7 review
check-distance 8 check
check-route 8 missing
check-double 8 duplicate
journal-entry 4 journal
journal 4 journals
share 5 share
recording 8 recording
paused 8 paused
settings 4 settings
privacy 4 privacy
private-places 4 private
imports 4 imports
export 4 export
credits 4 credits
notifications 4 notifications"
for look in light dark; do
  shot "welcome-$look" $look 4
  shot "first-choice-$look" $look 4 -mbOpen choice
  shot "home-empty-track-$look" $look 4 "${new[@]}" -mbChose track
  shot "home-empty-on-$look" $look 4 "${new[@]}" -mbChose track -mbTracks YES -mbAllowed YES
  shot "home-empty-no-$look" $look 4 "${new[@]}" -mbChose track -mbTracks YES -mbDenied YES
  shot "home-example-$look" $look 4 "${new[@]}" -mbExample YES
  shot "bring-history-$look" $look 4 -mbOpen bring
  shot "import-steps-$look" $look 4 -mbOpen steps
  shot "atlas-ready-$look" $look 4 -mbExample YES -mbOpen ready
  shot "tracking-$look" $look 4 -mbOpen tracking
  shot "home-empty-$look" $look 4 "${new[@]}"
  while read -r name wait screen; do shot "$name-$look" $look "$wait" "${mine[@]}" -mbOpen "$screen"; done <<< "$plain"
  shot "timeline-$look" $look 7 "${mine[@]}" -mbToday 2026-08-08 -mbOpen timeline
  shot "replay-$look" $look 10 "${mine[@]}" -mbShare 0.604 -mbOpen replay
  shot "memories-$look" $look 4 "${mine[@]}" -mbToday 2026-06-02 -mbOpen memories
  for p in 1 2 3 4 5; do shot "recap-$p-$look" $look 9 "${mine[@]}" -mbOpen recap -mbPage $p; done
  shot "miles-explained-$look" $look 5 "${mine[@]}" -mbOpen home -mbSheet miles
  shot "add-journey-$look" $look 9 "${mine[@]}" -mbSheet journey -mbFill YES
  shot "add-flight-$look" $look 8 "${mine[@]}" -mbSheet flight -mbFill YES
  shot "edit-trip-$look" $look 5 "${mine[@]}" -mbOpen trip -mbSheet edittrip
  shot "split-$look" $look 10 "${mine[@]}" -mbOpen journey -mbSheet split
  shot "edit-journey-$look" $look 5 "${mine[@]}" -mbOpen journey -mbSheet editjourney
  shot "write-$look" $look 5 "${mine[@]}" -mbOpen memories -mbSheet write
done
# Opening a backup, recording by hand and canceling.
python3 - <<'END'
import json, os
os.makedirs('/tmp/milebook-test/shots', exist_ok=True)
day = lambda i, h, m: f"2026-{i // 28 + 1:02d}-{i % 28 + 1:02d}T{h:02d}:{m:02d}:00.000-06:00"
json.dump([{"startTime": day(i, 9, 0), "endTime": day(i, 9, 40), "activity": {"probability": "0.7", "start": "geo:39.700000,-105.000000", "end": f"geo:{39.8 + i % 9 / 20:.6f},-104.900000",
           "topCandidate": {"type": "in passenger vehicle", "probability": "0.8"}, "distanceMeters": "19000"}} for i in range(120)], open('/tmp/milebook-test/shots/Timeline.json', 'w'))
open('/tmp/milebook-test/shots/Milebook backup 2026-11-20.json', 'w').write('{"milebook": 1}')
END
files=/tmp/milebook-test/shots
for look in light dark; do
  shot "button-cancel-$look" $look 7 -mbOpen bring -mbFile $files/Timeline.json -mbHold 0.7
  shot "button-canceled-$look" $look 7 -mbOpen bring -mbFile $files/Timeline.json -mbHold 0.7 -mbCancel YES
  shot "button-not-a-backup-$look" $look 5 -mbOpen bring -mbFile $files/Timeline.json -mbBackup YES
  shot "button-damaged-$look" $look 5 -mbOpen bring -mbFile "$files/Milebook backup 2026-11-20.json"
  shot "button-ready-$look" $look 5 "${new[@]}" -mbOpen "ready to record"
done
# Your own travels. A trip is always its map, also with access to the photos; days, Memories and the journal show the photos.
# Access to the photos is given before this script runs: see mac.yml.
for look in light dark; do
  for side in without with; do
    if [[ $side = with ]]; then own=("${new[@]}" -mbMine YES -mbPhotos on); else own=("${new[@]}" -mbMine YES); fi
    while read -r name wait screen more; do shot "$name-$side-$look" $look "$wait" "${own[@]}" -mbOpen "$screen" $more; done <<< "photos-day 11 timeline -mbToday 2026-08-08
photos-memories 12 memories -mbToday 2026-06-02
photos-memories-no-day 12 memories
photos-entry 8 journal
photos-write 6 memories -mbSheet write"
  done
  while read -r name wait screen more; do shot "$name-$look" $look "$wait" "${own[@]}" -mbOpen "$screen" $more; done <<< "photos-home 9 home
photos-trips 11 trips
photos-trip 12 trip
photos-edit-trip 16 trip -mbSheet edittrip
photos-share-without 9 share
photos-share-with 9 share -mbPoster example-maroon-bells"
done
for look in light dark; do for s in settings privacy; do shot "photos-$s-$look" $look 6 "${new[@]}" -mbMine YES -mbPhotos on -mbOpen $s; done; done
xcrun simctl ui "$sim" content_size accessibility-extra-large
for s in trip trips; do shot "large-photos-$s-light" light 9 "${new[@]}" -mbMine YES -mbOpen $s; done
xcrun simctl ui "$sim" content_size large
# Nothing there yet, no permission, no connection.
for s in map timeline insights trips passport memories journals review imports notifications private export; do shot "empty-$s-light" light 4 "${new[@]}" -mbOpen $s; done
shot "insights-december-light" light 4 "${mine[@]}" -mbToday 2026-12-28 -mbOpen insights
shot "ready-to-record-light" light 5 "${new[@]}" -mbOpen "ready to record"
shot "ready-to-record-dark" dark 5 "${new[@]}" -mbOpen "ready to record"
shot "rough-recording-light" light 5 "${new[@]}" -mbRough YES -mbOpen "ready to record"
shot "denied-tracking-light" light 5 "${new[@]}" -mbDenied YES -mbOpen trackingon
shot "denied-recording-light" light 5 "${new[@]}" -mbDenied YES -mbOpen "ready to record"
shot "denied-settings-light" light 5 "${new[@]}" -mbDenied YES -mbOpen settings
shot "offline-trip-light" light 5 "${mine[@]}" -mbOffline YES -mbOpen trip
shot "offline-map-dark" dark 6 "${mine[@]}" -mbOffline YES -mbOpen map
shot "offline-journey-light" light 6 "${mine[@]}" -mbOffline YES -mbOpen journey
shot "offline-recap-light" light 7 "${mine[@]}" -mbOffline YES -mbOpen recap -mbPage 2
shot "offline-place-light" light 5 "${mine[@]}" -mbOffline YES -mbSheet place
for s in home journey insights activity; do shot "km-$s-light" light 8 "${mine[@]}" -mbUnits kilometers -mbOpen $s; done
xcrun simctl ui "$sim" content_size accessibility-extra-large
for s in home trip insights day review settings journal flight; do shot "large-$s-light" light 8 "${mine[@]}" -mbOpen $s; done
shot "large-home-empty-light" light 4 "${new[@]}"
shot "large-welcome-light" light 4
shot "large-first-choice-light" light 4 -mbOpen choice
shot "large-ready-light" light 5 "${new[@]}" -mbOpen "ready to record"
shot "large-recording-light" light 8 "${mine[@]}" -mbOpen recording
shot "large-bring-light" light 4 -mbOpen bring
shot "large-tracking-light" light 4 -mbOpen tracking
shot "large-cancel-light" light 7 -mbOpen bring -mbFile $files/Timeline.json -mbHold 0.7
xcrun simctl ui "$sim" content_size large
