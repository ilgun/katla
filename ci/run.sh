#!/bin/bash
# The steps of the check, on a Mac. Used by build.yml and by the Mac that stays on (serve.sh).
#
#   ci/run.sh build            compile the app and its tests for the simulator
#   ci/run.sh unit             unit tests
#   ci/run.sh ui [Class/test]  UI tests on the closed phone, all of them or one
#   ci/run.sh folds [Class/test] the tests that fold the phone while reading; "A B" runs two classes
#   ...="Class@20"              with ROUNDS=20: the tests that repeat do so that often
#   ci/run.sh shots            pictures in every pose
#   ci/run.sh release          a Release build for a device, not signed, packed as Katla.ipa
#
# unit, ui, folds and shots need "build" first and a booted iPhone Duo's identifier (not its name) in
# HINGE_DEVICE.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${OUT:-$PWD/out}
derived=${DERIVED:-$PWD/build}
app=io.github.ilgun.katla
mkdir -p "$out"

# Shows the lines that matter and keeps the whole log in $out.
# Collecting diagnostics after a failed test takes minutes, so it is off.
xcode() {
  local log=$1 show=$2
  shift 2
  xcodebuild "$@" -project Katla.xcodeproj -scheme Katla CODE_SIGNING_ALLOWED=NO 2>&1 \
    | tee "$out/$log.log" | grep --line-buffered -E "error:|\*\* |$show"
}

tests() {
  local log=$1 show=$2
  shift 2
  rm -rf "${out:?}/${log:?}.xcresult"
  xcode "$log" "$show" test-without-building -destination "id=$HINGE_DEVICE" -derivedDataPath "$derived" \
    -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath "$out/$log.xcresult" "$@" || return
  # xcodebuild also succeeds when a test name matches nothing.
  if ! grep -qE "Test Case '.*' passed|✔ Test ([^ ]+\(|\")" "$out/$log.log"; then
    echo "error: no test ran. Is the name right?"
    return 1
  fi
}

build() {
  xcode build "warning: .*Katla" build-for-testing -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$derived" ARCHS=arm64
}

unit() {
  tests unit "✔|✘|Test run" -skip-testing:KatlaUITests || return
  # A test that stood still for ten minutes passed all the same (run 52169968109).
  if grep -E "✔ Test [^ ]+\(.* passed after [0-9]{3,}\." "$out/unit.log"; then
    echo "error: this unit test took far too long"
    return 1
  fi
}

load() { sysctl -n vm.loadavg | awk '{ print $2 }'; }

busy() { awk -v load="$(load)" 'BEGIN { exit !(load > 20) }'; }

# A simulator that has just started spends minutes on wallpapers and indexing. On the 3-core Mac
# that left the app paged out, and UI queries timed out. So wait for it, and if that is not enough,
# stop this simulator's wallpaper processes. The tests run either way.
settle() {
  local began=$SECONDS label
  echo "Load before the UI tests: $(load) on $(sysctl -n hw.ncpu) cores"
  while ((SECONDS - began < 90)) && busy; do sleep 10; done
  echo "Load after waiting $((SECONDS - began)) s: $(load)"
  busy || return 0
  while read -r label; do
    echo "Stopping $label in the simulator"
    xcrun simctl spawn "$HINGE_DEVICE" launchctl stop "$label" || true
  done < <(xcrun simctl spawn "$HINGE_DEVICE" launchctl list | awk 'tolower($3) ~ /poster|backgroundshortcutrunner/ { print $3 }')
  began=$SECONDS
  while ((SECONDS - began < 60)) && busy; do sleep 10; done
  if busy; then echo "The load did not settle: $(load)"; else echo "Load now: $(load)"; fi
}

# hinge waits 30 s for the display, which a busy Mac can need minutes for. Tests must not start before.
closed_first() {
  local began=$SECONDS
  if hinge close --wait; then return; fi
  while ((SECONDS - began < ${FOLD_LIMIT:-300})); do
    if switched close; then echo "Closed after $((SECONDS - began)) s"; return; fi
    sleep 5
  done
  echo "error: the phone did not close"
  return 1
}

# The first launch on a simulator that has just started can take minutes, and XCTest gives up after
# about two: runs 51932801470 and 52025325219 failed in their first test, and the rest passed. So
# launch once by hand, wait until the app is free, and let the tests start from there.
first_launch() {
  local began=$SECONDS pid
  xcrun simctl install "$HINGE_DEVICE" "$derived/Build/Products/Debug-iphonesimulator/Katla.app" || return 0
  xcrun simctl launch --terminate-running-process "$HINGE_DEVICE" "$app" -sample || true
  while ((SECONDS - began < ${FOLD_LIMIT:-300})); do
    pid=$(app_pid)
    if [[ -n $pid ]] && sample "$pid" 1 -file "$out/app-sample.txt" > /dev/null 2>&1 \
      && (($(idle_share "$out/app-sample.txt") >= 80)); then
      break
    fi
    sleep 5
  done
  echo "The first launch took $((SECONDS - began)) s, load $(load)"
  xcrun simctl terminate "$HINGE_DEVICE" "$app" || true
}

# The promise to the reader: the password typed into the invented sign-in page is kept nowhere, not
# in the app's data and not in its log. Only after the test that types it has passed. It sees what the
# log stores in readable form, as os_log's public values; what print writes is not stored at all.
promise() { # log of the tests, when they began
  local data log="$out/app-log.txt"
  grep -q "testSigningInAndOut\]' passed" "$out/$1.log" || return 0
  data=$(xcrun simctl get_app_container "$HINGE_DEVICE" "$app" data) || return 1
  if grep -ralF 'uydurma-sifre-7391' "$data"; then
    echo "error: the password is in the app's data, in the files above"
    # On a Mac that stays on, what was found would fail the next run too.
    xcrun simctl uninstall "$HINGE_DEVICE" "$app" || true
    return 1
  fi
  xcrun simctl spawn "$HINGE_DEVICE" log show --start "$2" --info --debug --style compact \
    --predicate 'process == "Katla"' > "$log" || return 1
  # A log with nothing in it would prove nothing.
  grep -q "Katla" "$log" || { echo "error: the app's log is empty"; return 1; }
  if grep -qF 'uydurma-sifre-7391' "$log"; then
    echo "error: the password is in the app's log"
    return 1
  fi
  echo "The password is not in the app's data or in its $(wc -l < "$log" | tr -d ' ') lines of log."
  rm -f "$log"
}

ui() { # [Class/test], or several with spaces between
  local result=0 angle name log=ui only=() since
  # A name of its own for each call, so that two in one job do not overwrite each other.
  [[ -z ${1:-} ]] || log=ui-${1//[^A-Za-z]/-}
  for name in ${1:-}; do
    if [[ $name == *@* ]]; then export TEST_RUNNER_ROUNDS=${name##*@}; name=${name%@*}; fi
    only+=("-only-testing:KatlaUITests/$name")
  done
  ((${#only[@]})) || only=(-only-testing:KatlaUITests)
  closed_first || return
  settle
  first_launch
  since=$(date '+%Y-%m-%d %H:%M:%S')
  tests "$log" "back swipe|Test Case|Executed" "${only[@]}" || result=$?
  xcrun simctl spawn "$HINGE_DEVICE" log show --start "$since" --style compact \
    --predicate 'process == "Katla" AND eventMessage CONTAINS "OLAYPROBE"' > "$out/order.txt" || true
  echo "The order in the app:"; sed -E 's/^[0-9-]+ //' "$out/order.txt" | cut -c1-120
  # The pictures the tests took, such as the list after going back.
  xcrun xcresulttool export attachments --path "$out/$log.xcresult" --output-path "$out/tests${log#ui}" || true
  angle=$(hinge get)
  echo "Hinge angle after the tests: $angle"
  awk -v a="$angle" 'BEGIN { exit !(a < 1) }' || result=1
  return "$result"
}

# hinge sometimes cannot read the displays of a busy simulator (run 52030141370). That says nothing
# about the app, so ask again.
shoot() {
  local try
  sleep 3
  for try in 1 2 3; do
    if hinge screenshot "$out/$1.png"; then return; fi
    echo "No picture of $1 at try $try"
    sleep 10
  done
  return 1
}

start() {
  xcrun simctl launch --terminate-running-process "$HINGE_DEVICE" "$app" "$@"
  sleep 5
}

app_pid() { pgrep -f "$HINGE_DEVICE.*Katla.app/Katla" | head -1 || true; }

# How much of one second the app's main thread spent waiting for events, in percent: near 100 when
# it is free, near 0 when it is stuck or busy.
idle_share() { # sample file
  awk '/com\.apple\.main-thread/ && !total { total = $1; inside = 1; next }
    inside && /Thread_[0-9]/ { inside = 0 }
    inside && /__CFRunLoopServiceMachPort / { for (i = 2; i <= NF; i++) if ($i == "__CFRunLoopServiceMachPort") idle += $(i - 1) }
    END { if (total) printf "%d\n", idle * 100 / total; else print 0 }' "$1"
}

# Whether the display that belongs to this pose is the only active one. hinge also wants its backlight
# on. On a busy Mac the simulator can leave that off for minutes with the app drawn on the display and
# idle (run 51937625349), so it is only reported here.
switched() { # open | close
  local active
  active=$(hinge posture | grep "(active)") || return 1
  [[ $(wc -l <<< "$active") -eq 1 ]] || return 1
  [[ $active != *"backlight: off"* ]] || echo "The simulator reports this display's backlight as off."
  if [[ $1 == close ]]; then [[ $active == *"(primary)"* ]]; else [[ $active != *"(primary)"* ]]; fi
}

evidence() {
  local pid d
  pid=$(app_pid)
  echo "App pid ${pid:-gone}, load $(sysctl -n vm.loadavg)"
  if [[ -n $pid ]]; then
    ps -o pid=,%cpu=,rss=,state= -p "$pid" || true
    sample "$pid" 5 -file "$out/fold-failed-app.txt" > /dev/null 2>&1 || echo "no sample of the app"
  fi
  hinge posture || true
  for d in LCD LCD-1; do
    xcrun simctl io "$HINGE_DEVICE" screenshot --display="$d" "$out/fold-failed-$d.png" > /dev/null 2>&1 \
      || echo "no picture of $d"
  done
}

# hinge gives the display 30 s to follow a fold. On a busy Mac that has taken minutes while the app
# sat idle. So wait longer for the same fold, without asking for another one, but only as long as the
# app is free: an app that stays busy fails the step, finished switch or not, and so does a display
# that never switches.
fold() { # open | close
  local to=$1 began=$SECONDS pid idle busy=0
  if hinge "$to" --wait 2> "$out/hinge-error.txt"; then return; fi
  cat "$out/hinge-error.txt"
  if grep -q "did not finish switching" "$out/hinge-error.txt"; then
    pid=$(app_pid)
    while [[ -n $pid && $(app_pid) == "$pid" ]] && ((SECONDS - began < ${FOLD_LIMIT:-300})); do
      # No sample says nothing either way: not stuck, and not shown to be free.
      if sample "$pid" 1 -file "$out/app-sample.txt" > "$out/sample-error.txt" 2>&1; then
        idle=$(idle_share "$out/app-sample.txt")
        echo "Waiting for the same $to: $((SECONDS - began)) s, app main thread idle $idle %, load $(sysctl -n vm.loadavg)"
        if ((idle < 50)); then busy=$((busy + 1)); else busy=0; fi
        if ((busy >= 3)); then echo "The app is not free: it may be what holds up the fold."; break; fi
        if ((busy == 0)) && switched "$to"; then
          echo "The display switched $((SECONDS - began)) s after the fold was asked for."
          return 0
        fi
      else
        echo "Waiting for the same $to: $((SECONDS - began)) s, no sample of the app: $(tail -1 "$out/sample-error.txt")"
      fi
      sleep 5
    done
  fi
  evidence
  return 1
}

# Opening and closing switch displays; the rest turns or half-opens the open phone, which the app
# sees as a window of another shape. "upright" is the way the phone opens, wider than high.
pose() { # open | close | turn | upright | half | flat
  case "$1" in
    open | close) fold "$1" ;;
    turn) hinge orient landscape-left ;;
    upright) hinge orient portrait ;;
    half) hinge half && echo "hinge reads $(hinge get)" ;;
    flat) hinge open && echo "hinge reads $(hinge get)" ;;
    *) return 1 ;;
  esac
}

# A fold test cannot reach hinge, which runs on the Mac. It asks for a pose in a file and is told
# "ok" or "failed", with the same patience and the same rules as the pictures.
answer_folds() { # folder
  local ask name result
  while true; do
    for ask in "$1"/ask-*; do
      name=${ask##*/ask-}
      # Not the temporary file a request is written through, whose name has a dot.
      [[ -e $ask && $name != *.* ]] || continue
      result=ok
      pose "$(cat "$ask")" >&2 || result=failed
      rm "$ask"
      echo "$result" > "$1/answer-$name"
      mv "$1/answer-$name" "$1/done-$name"
    done
    sleep 0.5
  done
}

folds() { # [Class/test]
  local dir helper result=0
  dir=$(mktemp -d /tmp/fold.XXXXXX)
  export TEST_RUNNER_FOLD_DIR=$dir
  answer_folds "$dir" &
  helper=$!
  ui "${1:-FoldTests}" || result=$?
  kill "$helper" 2> /dev/null || true
  # Whatever a test left, the next one starts closed and the way the phone opens.
  hinge orient portrait > /dev/null 2>&1 || true
  hinge close --wait > /dev/null 2>&1 || true
  return "$result"
}

# Every state the app can be held in with invented pages. The check is a stand-in, never the site.
states() { # closed | open
  local state
  for state in list-loading list-failed; do start -sample -state "$state"; shoot "$1-$state"; done
  start -sample -channel teknoloji; shoot "$1-channel"
  start -sample -channel seyahat; shoot "$1-channel-empty"
  for state in loading failed empty; do start -sample -open-first -state "$state"; shoot "$1-$state"; done
  start -check; shoot "$1-check"
  start -check -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXL; shoot "$1-check-large"
}

shots() {
  xcrun simctl install "$HINGE_DEVICE" "$derived/Build/Products/Debug-iphonesimulator/Katla.app"
  hinge close --wait
  start -sample; shoot closed-list
  start -sample -open-first; shoot closed-topic
  states closed
  start -sample -open-first
  # Folding must keep the topic: open and close again without starting over.
  fold open; shoot folded-open-topic
  fold close; shoot folded-closed-topic
  fold open
  start -sample; shoot open-list
  states open
  start -sample -open-first; shoot open-topic
}

release() {
  xcode release "warning: .*Katla" build -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath "$derived-release"
  package "$derived-release/Build/Products/Release-iphoneos/Katla.app"
}

# An .ipa is a zip with the app in a folder named Payload. It is not signed: the tool that installs
# it signs it with the owner's own Apple account.
package() { # the built app
  local stage
  stage=$(mktemp -d)
  mkdir "$stage/Payload"
  ditto "$1" "$stage/Payload/Katla.app"
  # Built for a phone and not for the simulator, or no tool can install it.
  [[ $(plutil -extract CFBundleSupportedPlatforms.0 raw "$1/Info.plist") == iPhoneOS ]] \
    || { echo "error: this is not a build for a phone"; return 1; }
  rm -f "$out/Katla.ipa"
  ditto -c -k --norsrc --keepParent "$stage/Payload" "$out/Katla.ipa"
  rm -rf "$stage"
  echo "Katla.ipa: $(lipo -archs "$1/Katla"), iOS $(plutil -extract MinimumOSVersion raw "$1/Info.plist") and up, $(du -h "$out/Katla.ipa" | cut -f1)"
}

case "${1:-}" in
  build | unit | shots | release) "$1" ;;
  ui) ui "${2:-}" ;;
  folds) folds "${2:-}" ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
