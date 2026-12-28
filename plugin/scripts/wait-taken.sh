#!/usr/bin/env bash
# Wait until a remote session has taken over a parked branch: its takeover pushes a "Taken over" commit there.
# Run it in the worktree (or clone) the work was parked from:
#
#   wait-taken.sh [--remote NAME] [--timeout SECONDS] BRANCH COMMIT     (as park.sh printed them)
#
# Exit: 0 taken over, 1 not yet when the time ran out (360 s), 2 usage, 3 the branch changed in some other way or is gone,
# 4 can't tell: at the last try the remote didn't answer, or the branch had moved but couldn't be fetched.
set -uo pipefail
remote=origin limit=360
while [[ ${1:-} == --* ]]; do
  [[ -n ${2:-} ]] || { echo "wait-taken: $1 needs a value" >&2; exit 2; }
  case $1 in --remote) remote=$2 ;; --timeout) limit=$2 ;; *) echo "wait-taken: unknown option $1" >&2; exit 2 ;; esac
  shift 2
done
h=${1:-} sha=${2:-}
[[ $# == 2 && $h == handoff/* && $sha =~ ^[0-9a-f]{40,64}$ && $limit =~ ^[0-9]+$ ]] ||
  { echo "usage: wait-taken.sh [--remote NAME] [--timeout SECONDS] handoff/BRANCH COMMIT" >&2; exit 2; }
url=$(git remote get-url --push "$remote" 2>/dev/null) || { echo "wait-taken: no remote called '$remote' here" >&2; exit 2; }
export GIT_TERMINAL_PROMPT=0
GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-$(git config core.sshCommand || echo ssh)} -o BatchMode=yes"; export GIT_SSH_COMMAND

bounded() {  # run a command for at most 20 seconds
  # shellcheck disable=SC2016  # perl's variables
  perl -e '$SIG{ALRM} = sub { kill "TERM", -$p; exit 124 }; alarm 20;
    $p = fork // exit 1; unless ($p) { setpgrp; exec @ARGV; exit 127 } waitpid $p, 0; exit($? ? 1 : 0)' "$@" </dev/null 2>/dev/null
}
end=$((SECONDS + limit))
while :; do
  unsure="$remote didn't answer"
  if at=$(bounded git ls-remote "$url" "refs/heads/$h"); then
    at=${at%%[[:space:]]*} unsure=''
    [[ -n $at ]] || { echo "wait-taken: $h isn't on $remote" >&2; exit 3; }
    if [[ $at == "$sha" ]]; then :
    elif ! bounded git fetch -q "$url" "refs/heads/$h"; then unsure="$h has moved to $at, but couldn't be fetched"
    else
      # The first commit after the parked one is the claim. Others may have followed it
      claim=''
      while IFS= read -r c; do
        [[ $(git rev-parse -q --verify "$c^") != "$sha" ]] || claim=$c
      done < <(git rev-list --ancestry-path "$sha..$at" 2>/dev/null)
      s=''
      [[ -z $claim ]] || s=$(git -c log.showSignature=false log -1 --format=%s "$claim")
      if [[ $s == "Taken over"* ]]; then echo "$h: $s"; exit 0; fi
      echo "wait-taken: $h changed, but not by a takeover of $sha" >&2; exit 3
    fi
  fi
  (( SECONDS < end )) || break
  sleep $(( end - SECONDS < 10 ? end - SECONDS : 10 ))
done
[[ -z $unsure ]] || { echo "wait-taken: can't tell whether it was taken over: $unsure" >&2; exit 4; }
echo "NOT taken over after $limit s: $h"; exit 1
