#!/bin/bash
# Runs on the Mac that stays on (warm-mac.yml). Waits for commits on the "try" branch, runs what
# each one asks for, and puts the log and pictures on the "mac-results" branch. ci/mac.sh is the
# other end. The simulator stays booted and only changed files are compiled again.
set -uo pipefail
repo="https://github.com/$GITHUB_REPOSITORY"
# "-2" on the second Mac, which the branch "warm-mac-2" starts; nothing on the first.
lane=${GITHUB_REF_NAME#warm-mac}
work="${RUNNER_TEMP:?}/try"
# A try is cut off after 15 minutes, so it waits less for a slow fold than the full check does.
export OUT="${RUNNER_TEMP:?}/out" DERIVED="${RUNNER_TEMP:?}/derived" FOLD_LIMIT=150
idle_limit=$((60 * 60))      # stop after an hour without work
life_limit=$((315 * 60))     # leaves room for the setup and one last try in the job's 355 minutes
default_limit=$((15 * 60))   # for one try

# The token is only for these git calls and is not passed on. That is tidiness, not a wall: code
# running here as the same user could still find it. Only people who can push to the repository can
# send code to this Mac, and it must stay that way.
token=$GITHUB_TOKEN
unset GITHUB_TOKEN
remote() {
  local header
  header="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$token" | base64)"
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader GIT_CONFIG_VALUE_0="$header" git "$@"
}

wanted() { remote ls-remote "$repo" "refs/heads/try$lane" 2>/dev/null | cut -f1; }

publish() { # sha, exit code
  local dir i
  dir=$(mktemp -d "${RUNNER_TEMP:?}/results.XXXXXX")
  # The result bundles are big, and what matters in them is already in the logs and pictures.
  rsync -a --exclude '*.xcresult' "$OUT/" "$dir/"
  echo "$1" > "$dir/sha"
  echo "$2" > "$dir/exit"
  git -C "$dir" init -q -b "mac-results$lane"
  git -C "$dir" add -A
  git -C "$dir" -c user.name=warm-mac -c user.email=warm-mac@users.noreply.github.com commit -qm "Result of $1"
  for ((i = 0; i < 30; i++)); do
    remote -C "$dir" push -qf "$repo" "mac-results$lane" && return
    sleep 10
  done
  echo "Could not publish the result of $1"
  return 1
}

prepare() { # sha
  remote -C "$work" fetch -q --depth 1 "$repo" "$1" \
    && git -C "$work" checkout -qf --detach "$1" \
    && git -C "$work" clean -qfd \
    && (cd "$work" && xcodegen generate --use-cache --quiet)
}

run() { # sha: runs the steps in the commit's subject, such as "try: unit ui=BackSwipeTests"
  local steps step began result
  prepare "$1" || return
  read -ra steps <<< "$(git -C "$work" log -1 --format=%s | sed 's/^try: //')"
  # Always compile, or the tests would run on the code of the try before.
  [[ ${steps[0]} == build || ${steps[*]} == release ]] || steps=(build "${steps[@]}")
  for step in "${steps[@]}"; do
    began=$SECONDS
    result=0
    echo "== $step"
    if [[ $step == *=* ]]; then
      bash "$work/ci/run.sh" "${step%%=*}" "${step#*=}" || result=$?
    else
      bash "$work/ci/run.sh" "$step" || result=$?
    fi
    echo "== $step took $((SECONDS - began)) s, exit $result"
    [[ $result == 0 ]] || return "$result"
  done
}

if [[ ${1:-} == warm ]]; then   # compile once before the simulator starts, which slows the Mac down
  git init -q "$work"
  prepare "$GITHUB_SHA" && bash "$work/ci/run.sh" build
  exit
fi

done_sha=$(remote ls-remote "$repo" "refs/heads/mac-results$lane" | cut -f1)
if [[ -n $done_sha ]]; then
  remote -C "$work" fetch -q --depth 1 "$repo" "$done_sha"
  done_sha=$(git -C "$work" show "$done_sha:sha")
fi
echo "Ready"
idle_since=$SECONDS
set -m   # every try gets its own process group, so all of it can be stopped
while ((SECONDS < life_limit && SECONDS - idle_since < idle_limit)); do
  sha=$(wanted)
  if [[ -z $sha || $sha == "$done_sha" ]]; then
    sleep 4
    continue
  fi
  echo "Trying $sha"
  began=$SECONDS
  # A fresh folder for each try, so an old picture is never taken for a new one.
  OUT=$(mktemp -d "${RUNNER_TEMP:?}/out.XXXXXX")
  run "$sha" > "$OUT/summary.txt" 2>&1 &
  job=$!
  verdict=
  while kill -0 "$job" 2>/dev/null; do
    sleep 2
    if ((SECONDS - began > default_limit)); then
      verdict="stopped after $default_limit s"
    elif (((SECONDS - began) % 10 < 2)); then
      newer=$(wanted)
      [[ -n $newer && $newer != "$sha" ]] && verdict="stopped for a newer try"
    fi
    if [[ -n $verdict ]]; then
      kill -TERM -- "-$job"
      sleep 3
      kill -KILL -- "-$job" 2>/dev/null
      break
    fi
  done
  wait "$job" 2>/dev/null
  result=$?
  [[ -z $verdict ]] || { result=124; echo "== $verdict" >> "$OUT/summary.txt"; }
  echo "== total $((SECONDS - began)) s on the Mac" >> "$OUT/summary.txt"
  cat "$OUT/summary.txt"
  # publish retries by itself. If it still fails the result is lost, and ci/mac.sh ends with exit 3
  # after its 45 minutes. Running the try again would not get it published.
  publish "$sha" "$result"
  done_sha=$sha
  idle_since=$SECONDS
done
echo "Stopping: no work for a while, or the six hours are nearly over"
