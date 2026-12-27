#!/bin/bash
# Try the working tree on a Mac that is already running, without committing to your branch.
#
#   ci/mac.sh unit                     run the unit tests
#   ci/mac.sh ui=BackSwipeTests        run one UI test class (or Class/test)
#   ci/mac.sh unit ui shots            unit tests, all UI tests, pictures in every pose
#   ci/mac.sh build                    only compile
#   ci/mac.sh start | stop | status
#
# It always compiles first. Steps are those of ci/run.sh and stop at the first failure.
# Results land in .mac/<commit>/. Exit code 3 means that nothing was tested.
# One try at a time: a new one replaces the one that is running.
# The repository is public, so whatever is tried is public too.
#
# A second branch can have a second Mac, so that two people do not stop each other's tries: write 2
# into the file "mac-lane" in the git folder of its worktree ("git rev-parse --absolute-git-dir").
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
lane=$(cat "$(git rev-parse --absolute-git-dir)/mac-lane" 2>/dev/null || true)
case "$lane" in "" | 2 | 3) ;; *) echo "There is no Mac \"$lane\", only the first one, 2 and 3"; exit 2 ;; esac
lane=${lane:+-$lane}

running() {
  gh run list --repo "$repo" --branch "warm-mac$lane" --limit 5 --json databaseId,status \
    --jq '[.[] | select(.status != "completed")][0].databaseId // empty'
}

start() {
  if [[ -n $(running) ]]; then echo "The Mac is already on or starting"; return; fi
  # An empty commit, so that every start is a new push.
  git push -qf origin "$(git commit-tree 'HEAD^{tree}' -p HEAD -m 'Start the Mac'):refs/heads/warm-mac$lane"
  echo "Starting a Mac. A try sent now waits for it."
}

snapshot() { # the working tree as a commit, leaving the branch and the index alone
  local path
  GIT_INDEX_FILE="$(git rev-parse --absolute-git-dir)/mac-index"
  export GIT_INDEX_FILE
  git read-tree HEAD
  git add -u
  # New files only from the project's own folders, so nothing private is sent by accident.
  for path in Katla KatlaTests KatlaUITests ci; do [[ ! -d $path ]] || git add -- "$path"; done
  git commit-tree "$(git write-tree)" -p HEAD -m "try: $*"
}

answered() { # sha: fetch the newest result and see whether it is ours
  git fetch -q --depth 1 origin "+refs/heads/mac-results$lane:refs/mac/results$lane" 2>/dev/null \
    && [[ $(git show "refs/mac/results$lane:sha") == "$1" ]]
}

try() {
  local sha dir refs newest result code alive began=$SECONDS seen="" replaced=""
  [[ -n $(running) ]] || start
  sha=$(snapshot "$@")
  dir=.mac/${sha:0:7}
  git push -qf origin "$sha:refs/heads/try$lane" 2>/dev/null
  echo "Sent ${sha:0:7}: $*"
  while ((SECONDS - began < 45 * 60)); do
    sleep 3
    # A failed look is no news, not a failed test.
    refs=$(git ls-remote origin "refs/heads/try$lane" "refs/heads/mac-results$lane" 2>/dev/null) || continue
    newest=$(awk -v ref="refs/heads/try$lane" '$2 == ref { print $1 }' <<< "$refs")
    result=$(awk -v ref="refs/heads/mac-results$lane" '$2 == ref { print $1 }' <<< "$refs")
    if [[ -n $result && $result != "$seen" ]]; then
      if answered "$sha"; then
        mkdir -p "$dir"
        git archive "refs/mac/results$lane" | tar -x -C "$dir"
        cat "$dir/summary.txt"
        code=$(cat "$dir/exit")
        echo "Exit $code after $((SECONDS - began)) s. Log and pictures: $dir"
        return "$code"
      fi
      [[ $(git rev-parse -q --verify "refs/mac/results$lane") != "$result" ]] || seen=$result
    fi
    if [[ $newest != "$sha" ]]; then
      # The result of a try that was stopped still comes, so wait a little for it.
      replaced=${replaced:-$SECONDS}
      if ((SECONDS - replaced > 60)); then
        echo "Replaced by a newer try before it finished. Nothing was tested."
        return 3
      fi
    fi
    if ((SECONDS - began > 60 && (SECONDS - began) % 60 < 5)); then
      alive=$(running) || alive=unknown
      if [[ -z $alive ]] && ! answered "$sha"; then
        echo "The Mac stopped before it answered. Send the try again to start a new one."
        return 3
      fi
    fi
  done
  echo "No answer after 45 minutes. See: ci/mac.sh status"
  return 3
}

case "${1:-}" in
  "") sed -n '2,14p' "$0"; exit 2 ;;
  start) start ;;
  stop) id=$(running); [[ -z $id ]] || gh run cancel --repo "$repo" "$id" ;;
  status) gh run list --repo "$repo" --branch "warm-mac$lane" --limit 3 ;;
  *) try "$@" ;;
esac
