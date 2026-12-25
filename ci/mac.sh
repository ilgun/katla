#!/bin/bash
# Try the working tree on a Mac that is already running, without committing to your branch.
#
#   ci/mac.sh build unit                     compile, then run the unit tests
#   ci/mac.sh build ui=BackSwipeTests        compile, then run one UI test class
#   ci/mac.sh build shots                    compile, then take the pictures
#   ci/mac.sh start | stop | status
#
# Steps are those of ci/run.sh and stop at the first failure. Results land in .mac/<commit>/.
# One try at a time: a new one replaces the one that is running.
# The repository is public, so whatever is tried is public too.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)

running() {
  gh run list --repo "$repo" --branch warm-mac --limit 5 --json databaseId,status \
    --jq '[.[] | select(.status != "completed")][0].databaseId // empty'
}

start() {
  if [[ -n $(running) ]]; then echo "The Mac is already on or starting"; return; fi
  # An empty commit, so that every start is a new push.
  git push -qf origin "$(git commit-tree 'HEAD^{tree}' -p HEAD -m 'Start the Mac'):refs/heads/warm-mac"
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

try() {
  local sha limit=$((SECONDS + 45 * 60)) seen="" now code dir
  [[ -n $(running) ]] || start
  sha=$(snapshot "$@")
  dir=.mac/${sha:0:7}
  git push -qf origin "$sha:refs/heads/try"
  echo "Sent ${sha:0:7}: $*"
  while ((SECONDS < limit)); do
    now=$(git ls-remote origin refs/heads/mac-results | cut -f1) || now=$seen
    if [[ -n $now && $now != "$seen" ]]; then
      seen=$now
      git fetch -q --depth 1 origin "+refs/heads/mac-results:refs/mac/results"
      if [[ $(git show refs/mac/results:sha) == "$sha" ]]; then
        mkdir -p "$dir"
        git archive refs/mac/results | tar -x -C "$dir"
        cat "$dir/summary.txt"
        code=$(cat "$dir/exit")
        echo "Exit $code. Log and pictures: $dir"
        return "$code"
      fi
    fi
    sleep 4
  done
  echo "No answer after 45 minutes. See: ci/mac.sh status"
  return 1
}

case "${1:-}" in
  "") sed -n '2,12p' "$0"; exit 2 ;;
  start) start ;;
  stop) id=$(running); [[ -z $id ]] || gh run cancel --repo "$repo" "$id" ;;
  status) gh run list --repo "$repo" --branch warm-mac --limit 3 ;;
  *) try "$@" ;;
esac
