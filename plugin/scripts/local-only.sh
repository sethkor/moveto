#!/usr/bin/env bash
# What exists only on this machine, in the repositories you name. Changes no branch, index or file; it fetches.
#
#   local-only.sh [--no-fetch] DIR...
#
# DIR is anywhere in a repository, or a folder of clones (looked through LOCAL_ONLY_DEPTH folders deep, 4). Every
# worktree of each repository found is checked.
# One line per finding, then a count:
#   dirty      <worktree>  <branch>  <n> file(s)     changes on no handoff/ branch
#   unpushed   <worktree or clone>  <branch>  <n> commit(s), last <date>
#   stash      <clone>  <n>
#   no-remote  <clone>                               none, or only a folder on this machine
#   WARN       <what>  ...                           not found, not read, or the remote didn't answer
# and, not a finding:
#   parked     <worktree>  <branch>  <handoff branch>   its files, as they are now, are all there
# It asks each remote what it has now, so a branch deleted there doesn't count. --no-fetch doesn't ask: it goes by the
# last fetch, so it can't tell you it's safe to leave.
# Ignored files aren't looked at. LOCAL_ONLY_TIMEOUT is the limit in seconds for each call to a remote (20).
# Exit: 0 nothing is only here, 1 something is (or a WARN), 2 usage.
set -uo pipefail
fetch=1
[[ ${1:-} != --no-fetch ]] || { fetch=0; shift; }
[[ $# -gt 0 && ${1:-} != -* ]] || { echo "usage: local-only.sh [--no-fetch] DIR..." >&2; exit 2; }
t=${LOCAL_ONLY_TIMEOUT:-20} depth=${LOCAL_ONLY_DEPTH:-4}
[[ $t =~ ^[1-9][0-9]*$ ]] || t=20
[[ $depth =~ ^[1-9][0-9]*$ ]] || depth=4
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT

n=0
say() { echo "$*"; n=$((n + 1)); }

trees=() repos=()   # worktrees found, and each clone's common git folder
has() { local x=$1 y; shift; for y in "$@"; do [[ $x != "$y" ]] || return 0; done; return 1; }
add() {  # the worktree FOLDER is in
  local w c
  w=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) && w=$(cd "$w" 2>/dev/null && pwd -P) || return 1
  c=$(cd "$w" && cd "$(git rev-parse --git-common-dir)" 2>/dev/null && pwd -P) || return 1
  has "$w" ${trees[@]+"${trees[@]}"} || trees+=("$w")
  has "$c" ${repos[@]+"${repos[@]}"} || repos+=("$c")
}
for d in "$@"; do
  [[ -d $d ]] || { echo "local-only: no folder $d" >&2; exit 2; }
  found=0
  if add "$d"; then found=1; fi
  while IFS= read -r g; do
    if add "${g%/.git}"; then found=1; else say "WARN       ${g%/.git}  couldn't be read"; fi
  done < <(find "$d" -maxdepth $((depth + 1)) -name node_modules -prune -o -name .git -print -prune 2>"$tmp/find")
  # The loop is over once find is, so its errors are all there
  [[ ! -s $tmp/find ]] || say "WARN       $d  $(grep -c '' "$tmp/find") folder(s) in it couldn't be looked in: $(head -1 "$tmp/find")"
  [[ $found == 1 ]] || say "WARN       $d  no repository found in it"
done

# Each clone's other worktrees
for c in ${repos[@]+"${repos[@]}"}; do
  w=''
  while IFS= read -r l; do
    case $l in
      worktree\ *) w=${l#worktree } ;;
      bare) w='' ;;
      '')
        # For a submodule or a separate git folder, git names that folder here: its files were found above, or weren't
        if [[ -n $w && -d $w ]] && ! add "$w"; then
          main=0
          for x in "${trees[@]}"; do [[ $(cd "$x" && cd "$(git rev-parse --git-dir)" && pwd -P) != "$c" ]] || main=1; done
          [[ $main == 1 ]] || say "WARN       $w  its files are somewhere else: name that folder too"
        fi
        w='' ;;
    esac
  done < <(git --git-dir="$c" worktree list --porcelain)
done

bounded() {  # run a command for at most $t seconds, never asking for anything
  # shellcheck disable=SC2016  # perl's variables
  GIT_TERMINAL_PROMPT=0 perl -e '$SIG{ALRM} = sub { kill "TERM", -$p; exit 124 }; alarm shift;
    $p = fork // exit 1; unless ($p) { setpgrp; exec @ARGV; exit 127 } waitpid $p, 0; exit($? ? 1 : 0)' "$t" "$@" </dev/null 2>/dev/null
}
remotes() {  # those that aren't a folder on this machine
  local r u
  while IFS= read -r r; do
    u=$(git --git-dir="$1" remote get-url --push "$r" 2>/dev/null) || continue
    case $u in /*|./*|../*|\~*|file:*) ;; *) echo "$r" ;; esac
  done < <(git --git-dir="$1" remote)
}
ask() {  # CLONE FILE: "<commit> <branch>" of everything its remotes have now
  local r u rc=0 sha ref missing
  GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-$(git --git-dir="$1" config core.sshCommand || echo ssh)} -o BatchMode=yes"
  export GIT_SSH_COMMAND
  : >"$2"
  while IFS= read -r r; do
    u=$(git --git-dir="$1" remote get-url --push "$r")
    bounded git --git-dir="$1" fetch -q "$r" || rc=1
    bounded git --git-dir="$1" ls-remote --heads "$u" >"$2.heads" || { rc=1; continue; }
    missing=()   # handoff/ branches a plain fetch didn't bring, such as in a single-branch clone
    while read -r sha ref; do
      echo "$sha $r/${ref#refs/heads/}" >>"$2"
      [[ $ref != refs/heads/handoff/* ]] || git --git-dir="$1" cat-file -e "$sha" 2>/dev/null || missing+=("$ref")
    done <"$2.heads"
    [[ ${#missing[@]} == 0 ]] || bounded git --git-dir="$1" fetch -q "$u" "${missing[@]}" || rc=1
  done < <(remotes "$1")
  return $rc
}
i=0
for c in ${repos[@]+"${repos[@]}"}; do
  if [[ $fetch == 1 ]]; then
    { ask "$c" "$tmp/$i" || : >"$tmp/$i.failed"; } &
    (( (i + 1) % 8 )) || wait
  else
    while IFS= read -r r; do
      git --git-dir="$c" for-each-ref --format="%(objectname) $r/%(refname:lstrip=3)" "refs/remotes/$r"
    done < <(remotes "$c") >"$tmp/$i"
  fi
  i=$((i + 1))
done
wait

ahead() {  # how many of COMMIT's commits no remote has
  { echo "$2"; sed 's/^/^/' "$3"; } | git --git-dir="$1" rev-list --count --stdin 2>/dev/null || echo '?'
}
last() { git --git-dir="$1" -c log.showSignature=false log -1 --format=%cs "$2" 2>/dev/null; }   # the day of COMMIT
parked_as() {  # the handoff/ branch holding exactly this worktree's files, if any
  local tree index sha name e f submodules
  # A submodule with changes of its own isn't on any branch of this repository
  ! grep -qE '^[12u] .. S(.M.|..U)' <<<"$(git --no-optional-locks -C "$1" status --porcelain=v2 --ignore-submodules=none 2>/dev/null)" ||
    return 1
  index=$(git -C "$1" rev-parse --git-path index)
  [[ $index == /* ]] || index=$1/$index
  rm -f "$tmp/index"
  [[ ! -e $index ]] || cp -p "$index" "$tmp/index" || return 1   # -p: see park.sh
  GIT_INDEX_FILE=$tmp/index git -C "$1" add -A --sparse 2>/dev/null || return 1
  # As park.sh: a repository inside this one isn't on the branch. It has lines of its own, or this one isn't parked
  submodules=$(git config -z -f "$1/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | tr '\0\n' '\n\t' | cut -f2-)
  while IFS= read -r -d '' e; do
    [[ $e == 160000\ * ]] || continue
    f=${e#*$'\t'}
    ! grep -qxF -- "$f" <<<"$submodules" && [[ -z $(git -C "$1" ls-tree HEAD -- ":(literal)$f" 2>/dev/null) ]] || continue
    has "$(cd "$1/$f" && pwd -P)" "${trees[@]}" && GIT_INDEX_FILE=$tmp/index git -C "$1" update-index --force-remove -- "$f" || return 1
  done < <(GIT_INDEX_FILE=$tmp/index git -C "$1" ls-files -s -z)
  tree=$(GIT_INDEX_FILE=$tmp/index git -C "$1" write-tree 2>/dev/null) || return 1
  while read -r sha name; do
    [[ $name == */handoff/* ]] || continue
    git -C "$1" diff --quiet --ignore-submodules=none "$tree" "$sha" -- ':(top)' ':(top,exclude).moveto' 2>/dev/null &&
      { echo "$name"; return 0; }
  done <"$2"
  return 1
}

i=0
for c in ${repos[@]+"${repos[@]}"}; do
  name=${c%/.git} seen=$'\n'
  # What the remotes have that's here too: the others can't tell us anything
  while read -r sha ref; do
    ! git --git-dir="$c" cat-file -e "$sha" 2>/dev/null || echo "$sha $ref"
  done <"$tmp/$i" >"$tmp/live"
  cut -d' ' -f1 "$tmp/live" >"$tmp/shas"
  if [[ -z $(remotes "$c") ]]; then say "no-remote  $name"
  elif [[ -e $tmp/$i.failed ]]; then say "WARN       $name  its remote didn't answer: what's below may be there"; fi
  i=$((i + 1))
  for w in "${trees[@]}"; do
    [[ $(cd "$w" && cd "$(git rev-parse --git-common-dir)" && pwd -P) == "$c" ]] || continue
    b=$(git -C "$w" branch --show-current)
    seen+=$b$'\n'
    if st=$(git --no-optional-locks -C "$w" status --porcelain --untracked-files=all --ignore-submodules=none 2>/dev/null); then
      if [[ -n $st ]]; then
        if p=$(parked_as "$w" "$tmp/live"); then echo "parked     $w  ${b:-detached}  $p"
        else say "dirty      $w  ${b:-detached}  $(grep -c '' <<<"$st") file(s)"; fi
      fi
    else say "WARN       $w  couldn't be read"; fi
    while IFS= read -r -d '' e; do   # files git was told not to look at
      case $e in S\ *|[hsmrck]\ *) ;; *) continue ;; esac
      f=${e#??}
      [[ ! -f $w/$f || $(git -C "$w" rev-parse -q --verify ":$f") == $(git -C "$w" hash-object --path="$f" -- "$f") ]] ||
        say "WARN       $w  $f has changes git was told not to look at (skip-worktree or assume-unchanged)"
    done < <(git -C "$w" ls-files -v -z)
    if h=$(git -C "$w" rev-parse -q --verify HEAD); then
      a=$(ahead "$c" "$h" "$tmp/shas")
      [[ $a == 0 ]] || say "unpushed   $w  ${b:-detached}  $a commit(s), last $(last "$c" "$h")"
    fi
  done
  while IFS= read -r b; do
    [[ $seen != *$'\n'"$b"$'\n'* ]] || continue
    a=$(ahead "$c" "refs/heads/$b" "$tmp/shas")
    [[ $a == 0 ]] || say "unpushed   $name  $b  $a commit(s), last $(last "$c" "refs/heads/$b")"
  done < <(git --git-dir="$c" for-each-ref --format='%(refname:lstrip=2)' refs/heads)
  # Not `git stash list`: it needs a worktree, so it fails in a bare clone. for-each-ref says nothing only if there's none
  s=$(git --git-dir="$c" for-each-ref --format=x refs/stash 2>&1); rc=$?
  if [[ $rc != 0 || -n $s ]]; then
    if s=$(git --git-dir="$c" -c log.showSignature=false reflog show --format=%h refs/stash 2>/dev/null); then
      say "stash      $name  $(grep -c '' <<<"$s")"
    else say "WARN       $name  its stashes couldn't be read"; fi
  fi
done
echo "$n finding(s) in ${#repos[@]} clone(s)"
[[ $n == 0 ]]
