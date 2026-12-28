#!/usr/bin/env bash
# Park a worktree's unfinished work on a new handoff/ branch on the remote. Nothing on this machine changes: not the
# branch, the index or the files (moveto.pushCommand, below, needs a branch of its own for a moment). Run it from the
# worktree:
#
#   park.sh [--handoff FILE] [--remote NAME] [--public-ok] [--allow PATH]... [--again] [--dry-run]
#
#   --handoff FILE  put FILE on the branch as .moveto/handoff.md
#   --remote NAME   push to this remote (default: origin)
#   --public-ok     the user agreed to publish this work: needed when the repository is public, internal (everyone in the
#                   company can read it; only gh can tell, without it one looks private), or can't be checked
#   --allow PATH    the user looked at PATH (from the repository's top) and it holds no secret; repeatable
#   --again         park it even if a handoff/ branch on the remote already has this same work (exit 5)
#   --dry-run       do every check and say what would be pushed
#
# The branch gets the current commit, then one commit holding every change that isn't ignored. That last commit is
# always there, so a takeover knows what to undo. Its [skip ci] stops most CI from running on it.
# It's made without `git commit`, so commit hooks don't run (unfinished work would often fail them). The checks below
# do run, and so do pre-push hooks (with moveto.pushCommand, below, only if the command runs them). What's staged isn't
# kept apart: the branch gets the files as they are now.
# A repository inside this one (a nested clone, another worktree) isn't included, and submodules only as the commit
# they're at. It names each one that needs parking from its own folder, and each changed file git was told not to look at
# (skip-worktree, assume-unchanged).
# Pushes have to go through a command of your own (a wrapper, a gateway)? Name it once:
#   git config --global moveto.pushCommand '/path/to/command'
# It's run with sh in a temporary worktree where the handoff/ branch is checked out, and must push that branch, under
# the same name, to origin (--remote NAME is refused with it: the checks here would be about another remote than the
# push). It can't ask you anything: a password or passphrase has to come from an agent or a keychain. The worktree and
# the local branch are removed afterwards. Killed with -9, it can't: then it's
# `git worktree prune` and `git branch -D handoff/...`.
# The branch's name ends in the time it was parked, in UTC.
# Prints "parked <branch> <commit>".
# Exit: 0 parked, 1 the push failed, 2 can't park this, 3 something looks like a secret, 4 public, internal or unknown
# repository, 5 already parked: a handoff/ branch there has the same files on the same commit, whatever its handoff says. It
# names that branch and pushes nothing, so that two sessions don't start on the same work.
set -uo pipefail
die() { local rc=$1; shift; echo "park: $*" >&2; exit "$rc"; }

remote=origin handoff='' public_ok=0 dry=0 again=0 allow=$'\n'
while [[ $# -gt 0 ]]; do
  case $1 in
    --handoff|--remote|--allow)
      [[ -n ${2:-} ]] || die 2 "$1 needs a value"
      case $1 in --handoff) handoff=$2 ;; --remote) remote=$2 ;; --allow) allow+=$2$'\n' ;; esac
      shift 2 ;;
    --public-ok) public_ok=1; shift ;;
    --again) again=1; shift ;;
    --dry-run) dry=1; shift ;;
    *) die 2 "unknown argument '$1' (the usage is at the top of this script)" ;;
  esac
done
if [[ -n $handoff ]]; then
  [[ -s $handoff ]] || die 2 "no handoff text in $handoff"
  handoff=$(cd "$(dirname "$handoff")" && pwd)/$(basename "$handoff")
fi

top=$(git rev-parse --show-toplevel 2>/dev/null) && cd "$top" || die 2 "not in a git worktree"
head=$(git rev-parse -q --verify 'HEAD^{commit}') || die 2 "this repository has no commits yet"
url=$(git remote get-url --push --all "$remote" 2>/dev/null) || die 2 "no remote called '$remote'"
[[ $url != *$'\n'* ]] || die 2 "'$remote' pushes to more than one address: name a remote with one, using --remote"
pushcmd=$(git config --get moveto.pushCommand)
[[ -z $pushcmd || $remote == origin ]] ||
  die 2 "moveto.pushCommand is set, and it pushes to origin: --remote $remote can't be used with it"
for op in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply; do
  [[ ! -e $(git rev-parse --git-path "$op") ]] ||
    die 2 "a merge, rebase, cherry-pick or revert is in progress ($op): finish or abort it first"
done
b=$(git branch --show-current)
b=${b:-detached}
b=${b#handoff/}
b=${b//[^A-Za-z0-9._\/-]/-}   # git allows names that mean something to a shell, and this one goes into commands

tmp=$(mktemp -d) || die 2 "can't make a temporary folder"
exec 3>&2   # where messages go, also while the push's output is being collected
pushing=0 made='' child=''   # pushing: it may be on the remote by now. The others are for moveto.pushCommand: the local handoff/ branch, and the command while it runs
cleanup() {
  if [[ -n $made ]]; then
    git worktree remove --force --force "$tmp/push" >/dev/null 2>&1
    if git update-ref -d "refs/heads/$made" "$commit" 2>/dev/null; then
      git config --local --remove-section "branch.$made" 2>/dev/null   # a push with -u leaves one
    elif git rev-parse -q --verify "refs/heads/$made" >/dev/null; then
      echo "park: moveto.pushCommand changed the branch, so the local branch $made was left here" >&3
    fi
  fi
  rm -rf "$tmp"
}
tell() { kill -s "$1" -- "-$child" 2>/dev/null || kill -s "$1" "$child" 2>/dev/null; }   # SIGNAL: to the push command, all of it
stopped() {  # EXIT CODE: the push command goes first, or it would carry on in a folder that's gone
  trap '' INT TERM HUP
  local gone=0
  if [[ -n $child ]]; then
    tell TERM
    tell CONT   # one stopped by the terminal, for asking it something, doesn't see TERM until then
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do tell 0 || { gone=1; break; }; sleep 0.5; done
    [[ $gone == 1 ]] || tell KILL   # it had 10 seconds. Only if it's there: its number may be another program's by now
    wait "$child" 2>/dev/null
  fi
  [[ $pushing == 0 ]] || echo "park: stopped while pushing: check $remote for $h before parking again" >&3
  exit "$1"
}
trap cleanup EXIT
trap 'stopped 130' INT
trap 'stopped 143' TERM
trap 'stopped 129' HUP

# A copy of the index, so the real one keeps what's staged. -p: git compares the index's time with each file's to
# notice an edit made in the same second
index=$(git rev-parse --git-path index)
if [[ -e $index ]]; then cp -p "$index" "$tmp/index" || die 2 "can't copy the index"
else GIT_INDEX_FILE=$tmp/index git read-tree "$head" || die 2 "can't read the current commit"; fi
GIT_INDEX_FILE=$tmp/index git add -A --sparse 2>"$tmp/err" || { cat "$tmp/err" >&2; die 2 "couldn't collect the changes"; }
if [[ -n $handoff ]]; then
  blob=$(git hash-object -w --no-filters "$handoff") &&
    GIT_INDEX_FILE=$tmp/index git update-index --add --cacheinfo "100644,$blob,.moveto/handoff.md" ||
    die 2 "couldn't add the handoff"
fi
# Repositories inside this one: git can only record which commit they're at
skipped=()
submodules=$(git config -z -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null | tr '\0\n' '\n\t' | cut -f2-)
while IFS= read -r -d '' e; do
  [[ $e == 160000\ * ]] || continue
  f=${e#*$'\t'}
  why="a repository of its own, with work in it: park it from its own folder"
  if grep -qxF -- "$f" <<<"$submodules"; then
    [[ -e $f/.git ]] || continue   # a submodule that isn't checked out
    [[ -z $(git -C "$f" status --porcelain --untracked-files=all 2>&1) &&
      $(git -C "$f" rev-list --count HEAD --not --remotes 2>/dev/null) == 0 ]] || skipped+=("$f is $why")
  else
    skipped+=("$f is $why")
    [[ -n $(git ls-tree "$head" -- ":(literal)$f") ]] ||
      GIT_INDEX_FILE=$tmp/index git update-index --force-remove -- "$f" || die 2 "couldn't leave out $f"
  fi
done < <(GIT_INDEX_FILE=$tmp/index git ls-files -s -z)
while IFS= read -r -d '' e; do
  case $e in S\ *|[hsmrck]\ *) ;; *) continue ;; esac
  f=${e#??}
  [[ ! -f $f || $(git rev-parse -q --verify ":$f") == $(git hash-object --path="$f" -- "$f") ]] ||
    skipped+=("$f has changes git was told not to look at (skip-worktree or assume-unchanged)")
done < <(git ls-files -v -z)
tree=$(GIT_INDEX_FILE=$tmp/index git write-tree) || die 2 "couldn't write the tree"
commit=$(git commit-tree "$tree" -p "$head" -m "moveto: parked work of $b [skip ci]") || die 2 "couldn't make the commit"

# What the remote has now. Not what it had at the last fetch: a branch may have been deleted there to take a secret back
heads=$(git ls-remote --heads "$url") || die 1 "NOT parked: $remote didn't answer"
newer=() parked=()   # branches this clone has an older copy of, and handoff/ branches it doesn't have
while read -r sha ref; do
  [[ -n $sha ]] || continue
  ! git cat-file -e "$sha" 2>/dev/null || continue
  if [[ $ref == refs/heads/handoff/* ]]; then [[ $again == 1 ]] || parked+=("$ref")
  elif git rev-parse -q --verify "refs/remotes/$remote/${ref#refs/heads/}" >/dev/null; then newer+=("$ref"); fi
done <<<"$heads"
get() { git fetch -q --no-tags --no-write-fetch-head --no-recurse-submodules "$url" "$@"; }
[[ ${#newer[@]} == 0 ]] || get "${newer[@]}" || die 1 "NOT parked: couldn't fetch from $remote"
# One deleted since the question above fails them all, so then ask for each. One that can't be had is only not compared
if [[ ${#parked[@]} != 0 ]] && ! get "${parked[@]}" 2>/dev/null; then
  for ref in "${parked[@]}"; do
    get "$ref" 2>/dev/null || echo "park: couldn't read ${ref#refs/heads/} on $remote, so it isn't known whether it has this same work" >&2
  done
fi
{
  echo "$commit"
  while read -r sha ref; do [[ -z $sha ]] || ! git cat-file -e "$sha" 2>/dev/null || echo "^$sha"; done <<<"$heads"
} >"$tmp/revs"

left_out() { local f; for f in ${skipped[@]+"${skipped[@]}"}; do echo "park: NOT included: $f" >&2; done; }

# Is this same work there already? The handoff's text differs from run to run, so .moveto/ isn't compared. A takeover adds
# commits after the parked one, so look at each one between the current commit and the branch's end
if [[ $again == 0 ]]; then
  while read -r sha ref; do
    [[ $ref == refs/heads/handoff/* ]] && git cat-file -e "$sha" 2>/dev/null || continue
    while read -r there parent _; do
      [[ $parent == "$head" ]] || continue
      git diff --quiet --ignore-submodules=none "$there" "$commit" -- ':(top)' ':(top,exclude).moveto' || continue
      since="not taken over yet"
      [[ $there == "$sha" ]] || since="taken over or changed since"
      left_out
      die 5 "NOT parked again: $remote already has this work: ${ref#refs/heads/} $there ($since). To park it all the same, use --again"
    done < <(git rev-list --parents --ancestry-path "$head..$sha")
  done <<<"$heads"
fi

# What this push would publish: every commit the remote doesn't have. File names first, then added lines.
# A finding names the file and the kind, never the text.
# (-c: for a merge, only what the merge itself changed, not what it brought in)
git -c log.showRoot=true -c log.showSignature=false log --format= --name-only -z -c --no-renames --diff-filter=AMT --stdin \
  <"$tmp/revs" >"$tmp/names" &&
  git -c core.quotePath=false -c log.showRoot=true -c log.showSignature=false log -p -c --format= --no-renames --no-color --no-ext-diff --no-textconv --text \
    --src-prefix=a/ --dst-prefix=b/ --stdin <"$tmp/revs" >"$tmp/patch" || die 2 "couldn't read what would be pushed"
found=$(ALLOW=$allow perl -e '
  my ($names, $patch) = @ARGV; my %ok = map { $_ => 1 } grep { length } split /\n/, $ENV{ALLOW}; my %hit;
  open my $n, "<", $names or die; { local $/ = "\0"; while (<$n>) { chomp; s/^\n+//; next unless length;
    my ($f) = m{([^/]+)$} or next;
    next if $f =~ /\.(example|sample|template|dist|pub)$/i;
    $hit{$_}{"its name"} = 1 if $f =~ /^\.env(\..+)?$|\.env$|\.(pem|key|p12|pfx|jks|keystore|kdbx|tfstate|tfvars)$|\.tfstate\.
      |^id_(rsa|dsa|ecdsa|ed25519)|^\.(npmrc|pypirc|netrc|git-credentials|pgpass)$|^credentials(\.json)?$/xi; } }
  my @p = (["a private key", qr/-----BEGIN [A-Z0-9 ]*PRIVATE KEY/], ["an AWS access key", qr/\b(?:AKIA|ASIA)[A-Z0-9]{16}\b/],
    ["a GitHub token", qr/\bgh[pousr]_[A-Za-z0-9]{36}|\bgithub_pat_[A-Za-z0-9_]{40}/], ["a GitLab token", qr/\bglpat-[\w-]{20}/],
    ["a Slack token", qr/\bxox[abeoprs]-[\w-]{10}/], ["an API key", qr/\bsk-[A-Za-z0-9_-]{32}|\bAIza[\w-]{35}/],
    ["a Stripe live key", qr/\b[rs]k_live_[A-Za-z0-9]{20}/], ["an npm token", qr/\bnpm_[A-Za-z0-9]{36}\b/],
    ["a JSON Web Token", qr/\beyJ[\w-]{10,}\.eyJ[\w-]{10,}\.[\w-]{20}/]);
  open my $d, "<", $patch or die; my ($f, $in) = ("?", 0);   # $in: how many +/- columns this hunk has
  while (<$d>) {
    if (/^diff --(git|cc|combined) /) { $in = 0; next }
    if (/^(@@+) /) { $in = length($1) - 1; next }
    if (!$in) { if (m{^\+\+\+ "?b/(.*?)"?\t?$}) { $f = $1 } next }
    next unless substr($_, 0, $in) =~ /\+/;
    for my $p (@p) { $hit{$f}{$p->[0]} = 1 if $_ =~ $p->[1] } }
  for my $f (sort keys %hit) { print "  $f  (", join(", ", sort keys %{$hit{$f}}), ")\n" unless $ok{$f} }
' "$tmp/names" "$tmp/patch") || die 2 "couldn't check for secrets"
[[ -z $found ]] || die 3 "NOT parked: these may hold a secret, and a pushed secret is a leaked one:
$found
Have the user look. Ignore the file, take the secret out, or, only if they say it's harmless, use --allow PATH.
One in an earlier commit stays in the branch's history until that commit is rewritten."

visibility() {  # public, internal, private or unknown
  local u=$url v code repo
  [[ $u =~ ^(https://([^/@]*@)?github\.com/|(ssh://)?git@(ssh\.)?github\.com(:443)?[:/])([^/]+/[^/]+)$ ]] || { echo unknown; return; }
  repo=${BASH_REMATCH[6]%.git}
  if v=$(gh api --hostname github.com "repos/$repo" --jq .visibility 2>/dev/null) && [[ $v =~ ^(public|private|internal)$ ]]; then
    echo "$v"; return
  fi
  # Without gh: GitHub tells a stranger "not found" for a private repository, and for an internal one
  code=$(curl -s -o /dev/null -m 15 -w '%{http_code}' "https://api.github.com/repos/$repo" 2>/dev/null)
  case $code in 200) echo public ;; 404) echo private ;; *) echo unknown ;; esac
}
if [[ $public_ok == 0 ]]; then
  case $(visibility) in
    private) ;;
    public) die 4 "NOT parked: the repository is public, so this work would be public at once. Ask the user, then use --public-ok" ;;
    internal) die 4 "NOT parked: the repository is internal, so everyone in the company that owns it could read this work at once. Ask the user, then use --public-ok" ;;
    *) die 4 "NOT parked: couldn't tell whether the repository is private. Ask the user, then use --public-ok" ;;
  esac
fi

left_out
h=handoff/$b-$(date -u +%m%d%H%M%S)
if [[ $dry == 1 ]]; then
  echo "would park $h: $(git rev-list --count --stdin <"$tmp/revs") commit(s), this one last:"
  git diff --stat "$head" "$commit"
  exit 0
fi
send() {
  local rc
  if [[ -z $pushcmd ]]; then git push --no-follow-tags --recurse-submodules=no "$remote" "$commit:refs/heads/$h"; return; fi
  made=$h
  git update-ref "refs/heads/$h" "$commit" "" || return 1
  # No hooks for the checkout: it's only there for the command to push from
  git -c core.hooksPath=/dev/null worktree add -q "$tmp/push" "$h" || return 1
  # A process group of its own, so that stopping it stops all of it
  # shellcheck disable=SC2016  # perl's variables
  GIT_TERMINAL_PROMPT=0 perl -e 'setpgrp; chdir shift or die "$!\n"; exec @ARGV or die "$!\n"' "$tmp/push" sh -c "$pushcmd" </dev/null 3>&- &
  child=$!
  wait "$child"; rc=$?
  child=''
  [[ $rc == 0 ]] || return 1
  # The command's word isn't enough: the branch has to be there
  [[ $(GIT_TERMINAL_PROMPT=0 git ls-remote "$url" "refs/heads/$h" </dev/null) == "$commit"[[:space:]]* ]] ||
    { echo "moveto.pushCommand said it worked, but $h isn't on $remote at $commit"; return 1; }
}
pushing=1
if ! send >"$tmp/out" 2>&1; then
  # A push can land and still report a failure, so ask before saying it didn't
  at=$(GIT_TERMINAL_PROMPT=0 git ls-remote "$url" "refs/heads/$h" 2>/dev/null </dev/null) || at=unknown
  if [[ $at == unknown ]]; then
    cat "$tmp/out" >&2; die 1 "the push failed and $remote didn't answer: check there for $h before parking again"
  elif [[ ${at%%[[:space:]]*} != "$commit" ]]; then
    cat "$tmp/out" >&2
    [[ -z $at ]] || die 1 "$h is on $remote, but at ${at%%[[:space:]]*}, not at the parked commit: look at it before parking again"
    die 1 "NOT parked: the push failed (above). The work is still only on this machine"
  fi
fi
echo "parked $h $commit"
