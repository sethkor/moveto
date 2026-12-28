#!/usr/bin/env bash
# Tests for plugin/scripts: throwaway repositories, and stand-ins for ssh (its "GitHub" is a local folder), gh and curl.
# No network and no credentials. TEST_BASH picks the bash the scripts run under.
set -uo pipefail
S=$(cd "$(dirname "$0")/../plugin/scripts" && pwd)
sh=${TEST_BASH:-bash}
tmp=$(cd "$(mktemp -d)" && pwd -P) || exit 1
trap 'rm -rf "$tmp"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_SSH_COMMAND
export HOME=$tmp GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=$tmp/gitconfig GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
mkdir "$tmp/bin" "$tmp/remotes"
export PATH=$tmp/bin:$PATH GH_SAYS=private CURL_SAYS=000
# shellcheck disable=SC2016  # for the stand-ins to expand
printf '#!/bin/sh\n[ -n "$GH_SAYS" ] && echo "$GH_SAYS"\n' >"$tmp/bin/gh"
# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf %%s "$CURL_SAYS"\n' >"$tmp/bin/curl"
cat >"$tmp/bin/ssh" <<'E'
#!/bin/sh
# ssh [options] git@host "git-upload-pack 'o/app.git'": run it in the folder of remotes. SSH_FAILS: fail, hang, or fail every second time
case ${SSH_FAILS:-} in
  hang) exec sleep 60 ;;
  second) echo >>"$REMOTES/calls"; [ $(($(wc -l <"$REMOTES/calls") % 2)) = 1 ] || exit 255 ;;
  ?*) exit 255 ;;
esac
for last; do :; done
cd "$REMOTES" && eval "exec git ${last#git-}"
E
chmod +x "$tmp/bin/"*
export REMOTES=$tmp/remotes GIT_SSH_VARIANT=ssh
app=git@github.com:o/app.git
git config --global init.defaultBranch main
git config --global protocol.file.allow always   # for the submodule

fails=0 out='' rc=0 c=$tmp/clones/app
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; echo "      ${out//$'\n'/$'\n'      }"; fails=$((fails + 1)); }
is() { if [[ $2 == "$3" ]]; then ok "$1"; else bad "$1: got '$2', wanted '$3'"; fi; }
has() { if grep -qE -- "$2" <<<"$out"; then ok "$1"; else bad "$1: no match for '$2'"; fi; }
hasnt() { if grep -qE -- "$2" <<<"$out"; then bad "$1: matches '$2'"; else ok "$1"; fi; }
park() { out=$(cd "$c" && "$sh" "$S/park.sh" --again "$@" 2>&1); rc=$?; }   # most tests park the same files
once() { out=$(cd "$c" && "$sh" "$S/park.sh" "$@" 2>&1); rc=$?; }
localonly() { out=$("$sh" "$S/local-only.sh" "$@" 2>&1); rc=$?; }
remote_branches() { git -C "$tmp/remotes/o/app.git" for-each-ref --format=x refs/heads/handoff | grep -c ''; }
state() { git -C "$c" status --porcelain; git -C "$c" rev-parse HEAD; git -C "$c" for-each-ref refs/heads; git -C "$c" diff --cached; }

git init -q --bare "$tmp/remotes/o/app.git"
git clone -q "$app" "$c" 2>/dev/null
echo base >"$c/a"; echo 'ignored' >"$c/.gitignore"
git -C "$c" add . && git -C "$c" commit -q -m base && git -C "$c" push -q origin main 2>/dev/null

echo "# nothing to do"
localonly "$tmp/clones"; is "local-only: clean" "$rc" 0; has "local-only: counts the clone" '^0 finding\(s\) in 1 clone'

echo "# parking"
git -C "$c" switch -q -c feature/x && git -C "$c" commit -q --allow-empty -m mine
echo staged >"$c/a"; git -C "$c" add a; echo changed >"$c/a"; echo new >"$c/new file"; echo no >"$c/ignored"
printf '# Handoff\nthe task\n' >"$tmp/h.md"
localonly "$c"; is "local-only: finds it" "$rc" 1; has "local-only: dirty" '^dirty .*feature/x  2 file'; has "local-only: unpushed" '^unpushed .*feature/x  1 commit\(s\), last [0-9]{4}-[0-9]{2}-[0-9]{2}$'
before=$(state)
park --dry-run --handoff "$tmp/h.md"; is "dry run: exit" "$rc" 0; is "dry run: pushes nothing" "$(remote_branches)" 0
has "dry run: says what" '^would park handoff/feature/x-[0-9]{10}: 2 commit'
park --handoff "$tmp/h.md"; is "park: exit" "$rc" 0
has "park: prints the branch and commit" '^parked handoff/feature/x-[0-9]{10} [0-9a-f]{40}$'
read -r _ h sha <<<"$(grep '^parked' <<<"$out")"
is "park: nothing changed here" "$(state)" "$before"
is "park: the files are on the branch" "$(git -C "$c" show "$sha:a" "$sha:new file" | tr '\n' ' ')" "changed new "
is "park: the handoff is" "$(git -C "$c" show "$sha:.moveto/handoff.md")" "$(cat "$tmp/h.md")"
is "park: ignored files aren't" "$(git -C "$c" ls-tree --name-only "$sha" ignored)" ""
is "park: skips CI" "$(git -C "$c" log -1 --format=%s "$sha" | grep -cF '[skip ci]')" 1
is "park: one commit on top" "$(git -C "$c" rev-parse "$sha^")" "$(git -C "$c" rev-parse HEAD)"
printf '# Handoff\nin other words\n' >"$tmp/h2.md"; n=$(remote_branches)
once --handoff "$tmp/h2.md"; is "park twice: refused, whatever the handoff says" "$rc $(remote_branches)" "5 $n"
has "park twice: says which has it" "already has this work: $h $sha \(not taken over yet\)"
sleep 1; once --again --handoff "$tmp/h2.md"; is "park twice, on purpose: exit" "$rc $(remote_branches)" "0 $((n + 1))"
git -C "$c" push -q origin ":refs/heads/$(awk '/^parked/ {print $2}' <<<"$out")" 2>/dev/null
echo more >>"$c/a"; once --dry-run; is "park twice: other files are other work" "$rc" 0; echo changed >"$c/a"
utc=$(date -u +%m%d%H); TZ=XXX-14 once --again --dry-run; utc="$utc|$(date -u +%m%d%H)"
has "park: the time in the name is UTC" "^would park handoff/feature/x-($utc)[0-9]{4}:"
localonly "$c"; is "local-only: all parked" "$rc" 0; has "local-only: says where" "^parked .*origin/$h\$"
echo more >>"$c/a"; localonly "$c"; is "local-only: changed since it was parked" "$rc" 1; echo changed >"$c/a"
(cd "$c" && mkdir -p sub && cd sub && "$sh" "$S/park.sh" --again --dry-run) >/dev/null 2>&1; is "park: from a subfolder" $? 0

git -C "$c" config status.showUntrackedFiles no; echo z >"$c/z"; localonly "$c"; is "local-only: untracked files, hidden by config" "$rc" 1
rm "$c/z"; git -C "$c" config --unset status.showUntrackedFiles
localonly --no-fetch "$c"; is "local-only: --no-fetch" "$rc" 0
SSH_FAILS=1 localonly "$c"; is "local-only: no answer" "$rc" 1; has "local-only: no answer, says so" '^WARN .*answer'
SECONDS=0; SSH_FAILS=hang LOCAL_ONLY_TIMEOUT=1 localonly "$c"; is "local-only: a hung remote" "$rc $((SECONDS < 30))" "1 1"
git clone -q --single-branch "$app" "$tmp/single" 2>/dev/null; cp "$c/a" "$c/new file" "$tmp/single/"
localonly "$tmp/single"; has "local-only: parked, seen from a single-branch clone" '^parked '

echo "# the same second"
echo v1 >"$c/racy"; git -C "$c" add racy; echo v2 >"$c/racy"; park
is "park: the newer text went" "$(git -C "$c" show "$(awk '/^parked/ {print $3}' <<<"$out"):racy")" v2
git -C "$c" push -q origin ":refs/heads/$(awk '/^parked/ {print $2}' <<<"$out")" 2>/dev/null; git -C "$c" rm -qf --cached racy; rm "$c/racy"

echo "# taking over, with the handoff's steps"
wait_taken() { out=$(cd "$c" && "$sh" "$S/wait-taken.sh" --timeout "$1" "$h" "$sha" 2>&1); rc=$?; }
wait_taken 0; is "wait-taken: not yet" "$rc" 1
take() {
  git clone -q "$app" "$1" 2>/dev/null && cd "$1" && git fetch -q origin "$h" && [[ $(git rev-parse FETCH_HEAD) == "$sha" ]] &&
    git switch -q --no-track -c feature/x "$sha" && git commit -q --allow-empty -m "Taken over by a remote Claude session, claim $2 [skip ci]"
}
(take "$tmp/r2" two) || bad "a second session starts too"
(take "$tmp/r1" one && git push -q origin "HEAD:refs/heads/$h" 2>/dev/null && git reset -q HEAD~2); is "takeover: works" $? 0
is "takeover: the branch's own commits" "$(git -C "$tmp/r1" log --format=%s | tr '\n' ' ')" "mine base "
is "takeover: the changes are uncommitted" "$(git -C "$tmp/r1" status --porcelain | tr '\n' ' ')" ' M a ?? .moveto/ ?? "new file" '
rm -f "$REMOTES/calls"; SSH_FAILS=second once; is "park twice: found although fetching them all at once failed" "$rc" 5
once; is "park twice: also once it's taken over" "$rc" 5; has "park twice: says so" "$h $sha \(taken over or changed since\)"
git -C "$tmp/r2" push -q origin "HEAD:refs/heads/$h" 2>/dev/null; is "takeover: a second one is refused" $? 1
(take "$tmp/r3" three); is "takeover: one that comes later stops" "$? $(git -C "$tmp/r3" branch --show-current)" "1 main"
out=$(git -C "$tmp/r3" log -1 --format=%s FETCH_HEAD 2>&1); has "takeover: because it found the claim" '^Taken over .*claim one'
wait_taken 0; is "wait-taken: taken over" "$rc" 0; has "wait-taken: says so" 'Taken over by'
localonly "$c"; is "local-only: still parked after the takeover" "$rc" 0
git -C "$tmp/r1" fetch -q origin "$h" && later=$(git -C "$tmp/r1" commit-tree -p FETCH_HEAD -m later 'FETCH_HEAD^{tree}') &&
  git -C "$tmp/r1" push -q origin "$later:refs/heads/$h" 2>/dev/null; wait_taken 0; is "wait-taken: more pushed after the claim" "$rc" 0
SSH_FAILS=1 wait_taken 0; is "wait-taken: no answer" "$rc" 4
rm -f "$REMOTES/calls"; SSH_FAILS=second wait_taken 0; is "wait-taken: moved, but can't be fetched" "$rc" 4
has "wait-taken: moved, but can't be fetched: says so" "can't tell .*couldn't be fetched"; hasnt "wait-taken: and not that it wasn't taken" 'NOT taken'
git -C "$c" push -q origin "+HEAD:refs/heads/$h" 2>/dev/null; wait_taken 0; is "wait-taken: moved some other way" "$rc" 3
git -C "$c" push -q origin ":refs/heads/$h" 2>/dev/null; wait_taken 0; is "wait-taken: gone" "$rc" 3
git -C "$c" update-ref "refs/remotes/origin/$h" "$sha"; localonly "$c"; has "local-only: parked once, but the branch is gone" '^dirty '
out=$("$sh" "$S/wait-taken.sh" main "$sha" 2>&1); is "wait-taken: only handoff/ branches" $? 2

echo "# secrets (made up here, in pieces)"
n=$(remote_branches)
echo x >"$c/.env"; park; is "secret: a file's name" "$rc" 3; has "secret: names the file" '^  \.env  \(its name\)'
park --allow .env --dry-run; is "secret: allowed" "$rc" 0; rm "$c/.env"
echo x >"$c/.env.example"; park --dry-run; is "secret: an example is fine" "$rc" 0; rm "$c/.env.example"
key=AKIA$(printf 'Q%.0s' {1..16}); echo "k = $key" >"$c/conf"; park; is "secret: an access key" "$rc" 3
has "secret: says which kind" '^  conf  \(an AWS access key\)'; hasnt "secret: never prints it" "$key"
cp "$c/conf" "$tmp/conf"; many() { printf "$1%.0s" $(seq "$2"); }
for key in "sk_""live_$(many a1 12)" "rk_""live_$(many Z9 12)" "npm_""$(many aB3 12)" "eyJ$(many hb 10).eyJ$(many zd 10).$(many S-_ 12)"; do
  echo "k = '$key'" >"$c/conf"; park --dry-run; is "secret: ${key:0:4}..." "$rc" 3; hasnt "secret: ${key:0:4}... isn't printed" "$key"
done
printf '%s\n' 'npm_config_registry_and_a_long_name_that_goes_on_for_ever=1' 'sk_live_YOUR_KEY_HERE' "sk_""test_$(many a1 12)" \
  'risk_live_updates_for_everyone_everywhere' 'eyJhbGciOiJIUzI1NiJ9' 'data.eyJustAName.eyJustAnotherName.x' >"$c/conf"
park --dry-run; is "secret: none in ordinary code" "$rc" 0; cp "$tmp/conf" "$c/conf"
git -C "$c" add conf && git -C "$c" commit -q -m oops -- conf && git -C "$c" rm -q conf && git -C "$c" commit -q -m gone -- conf
park; is "secret: in an earlier commit" "$rc" 3; git -C "$c" reset -q --mixed HEAD~2
printf -- '-----BEGIN %s KEY-----\n' PRIVATE >"$tmp/bad.md"; park --handoff "$tmp/bad.md"; is "secret: in the handoff" "$rc" 3
is "secret: nothing was pushed" "$(remote_branches)" "$n"

echo "# public repositories"
GH_SAYS=public park; is "public: refused" "$rc" 4
GH_SAYS=internal park; is "internal: refused" "$rc" 4; has "internal: says why" 'is internal'
GH_SAYS='' CURL_SAYS=200 park; is "public, without gh: refused" "$rc" 4
GH_SAYS='' CURL_SAYS=000 park; is "unknown: refused" "$rc" 4
is "public: nothing was pushed" "$(remote_branches)" "$n"
GH_SAYS='' CURL_SAYS=404 park; is "private, without gh: parked" "$rc" 0
sleep 1; GH_SAYS=public park --public-ok; is "public, agreed: parked" "$rc" 0
git -C "$c" remote add other git@example.com:o/app.git; park --remote other; is "not GitHub: refused" "$rc" 4; git -C "$c" remote remove other
git -C "$c" remote set-url --add --push origin "$app"; git -C "$c" remote set-url --add --push origin git@github.com:o/public.git
park; is "two push addresses: refused" "$rc" 2; git -C "$c" config --unset-all remote.origin.pushurl

echo "# hooks"
printf '#!/bin/sh\necho %s >>"%s/hooks"\n' commit "$tmp" >"$c/.git/hooks/pre-commit"; printf '#!/bin/sh\necho %s >>"%s/hooks"\n' push "$tmp" >"$c/.git/hooks/pre-push"
chmod +x "$c/.git/hooks/pre-commit" "$c/.git/hooks/pre-push"; sleep 1; park
is "hooks: only pre-push runs" "$rc $(cat "$tmp/hooks")" "0 push"; rm "$c/.git/hooks/pre-commit" "$c/.git/hooks/pre-push"

echo "# files git doesn't look at by itself"
echo one >"$c/hidden"; git -C "$c" add hidden; git -C "$c" commit -q -m hidden -- hidden
git -C "$c" update-index --skip-worktree hidden; echo two >"$c/hidden"; sleep 1; park
is "skip-worktree: parked" "$rc" 0; has "skip-worktree: names it" 'NOT included: hidden has changes'
localonly "$c"; is "skip-worktree: local-only finds it" "$rc" 1; has "skip-worktree: as a warning" '^WARN .*hidden has changes'
echo one >"$c/hidden"; localonly "$c"; hasnt "skip-worktree: unchanged is fine" 'hidden'
git -C "$c" update-index --no-skip-worktree hidden; git -C "$c" reset -q --mixed HEAD~1; rm "$c/hidden"
git clone -q "$app" "$tmp/sparse" 2>/dev/null; d=$tmp/sparse; mkdir "$d/in" "$d/out"; echo i >"$d/in/i"; echo o >"$d/out/o"
git -C "$d" add . && git -C "$d" commit -q -m dirs && git -C "$d" push -q origin HEAD:refs/heads/sparse 2>/dev/null
git -C "$d" sparse-checkout set in 2>/dev/null; mkdir -p "$d/out"; echo edited >"$d/out/o"
out=$(cd "$d" && "$sh" "$S/park.sh" 2>&1); is "sparse checkout: parked" $? 0
is "sparse checkout: with the edit outside it" "$(git -C "$d" show "$(awk '/^parked/ {print $3}' <<<"$out"):out/o")" edited

echo "# odd names and settings"
# shellcheck disable=SC2016  # the name is the point
odd='odd&$(id)'
git -C "$c" switch -q -c "$odd" 2>/dev/null; sleep 1; park; has "a branch name with shell text in it" '^parked handoff/odd---id--[0-9]{10} '
git -C "$c" switch -q feature/x; git -C "$c" branch -q -D "$odd"
git config --global log.showSignature true; echo x >"$c/.npmrc"; park; is "log.showSignature: the secret check still works" "$rc" 3
has "log.showSignature: and names the file" '^  \.npmrc '; rm "$c/.npmrc"; git config --global --unset log.showSignature

echo "# a secret taken back from the remote"
git clone -q "$app" "$tmp/leak" 2>/dev/null; d=$tmp/leak; git -C "$d" switch -q -c leak; echo s >"$d/.env"; git -C "$d" add .env; git -C "$d" commit -q -m leak
git -C "$d" push -q origin leak 2>/dev/null; git -C "$c" push -q origin :leak 2>/dev/null
out=$(cd "$d" && "$sh" "$S/park.sh" 2>&1); is "leak: this clone still thinks it's there" "$(git -C "$d" rev-parse -q --verify origin/leak >/dev/null && echo yes)" yes
has "leak: refused all the same" '^  \.env '

echo "# repositories inside the repository"
git init -q "$c/nested"; echo n >"$c/nested/n"; git -C "$c/nested" add n; git -C "$c/nested" commit -q -m n
sleep 1; park; is "nested: parked without it" "$rc" 0; has "nested: names it" 'NOT included: nested '
is "nested: isn't on the branch" "$(git -C "$c" ls-tree "$(awk '/^parked/ {print $3}' <<<"$out")" nested)" ""
once; is "nested, parked twice: refused" "$rc" 5; has "nested, parked twice: names it too" 'NOT included: nested '
localonly "$c"; is "nested: local-only finds it" "$rc" 1; has "nested: the rest is parked" '^parked .*/app '; has "nested: with no remote" '^no-remote .*/nested'; rm -rf "$c/nested"
git init -q --bare "$REMOTES/o/lib.git"; git clone -q git@github.com:o/lib.git "$tmp/lib" 2>/dev/null
echo l >"$tmp/lib/l"; git -C "$tmp/lib" add l; git -C "$tmp/lib" commit -q -m l; git -C "$tmp/lib" push -q origin main 2>/dev/null
git clone -q "$app" "$tmp/super" 2>/dev/null; git -C "$tmp/super" submodule --quiet add git@github.com:o/lib.git lib 2>/dev/null
c=$tmp/super; sleep 1; park; is "submodule, clean: parked" "$rc" 0; hasnt "submodule, clean: nothing left out" 'NOT included'
localonly "$c"; is "submodule, clean: all parked" "$rc" 0
echo more >"$c/lib/l"; sleep 1; park; has "submodule with changes: names it" 'NOT included: lib '
localonly "$c"; is "submodule with changes: found" "$rc" 1; has "submodule with changes: in its own folder" '^dirty .*/super/lib '
localonly "$c/lib"; has "submodule: from inside it" '^dirty .*/super/lib '
c=$tmp/clones/app

echo "# a push command of your own"
mypush() { printf '#!/bin/sh\n%s\n' "$1" >"$tmp/bin/my-push"; chmod +x "$tmp/bin/my-push"; }
whole() { state; git -C "$c" worktree list; cat "$c/.git/config"; }   # everything a push command could leave behind
git config --global moveto.pushCommand my-push; export OUT=$tmp/pushed
printf '#!/bin/sh\ntouch "%s/checkout-hook"\n' "$tmp" >"$c/.git/hooks/post-checkout"; chmod +x "$c/.git/hooks/post-checkout"
# shellcheck disable=SC2016  # for the stand-in to expand
mypush 'echo "$(git branch --show-current) $(cat a)" >"$OUT"; git push -q -u origin HEAD'
before=$(whole); sleep 1; park; is "push command: exit" "$rc" 0
read -r _ h sha <<<"$(grep '^parked' <<<"$out")"
is "push command: ran on the handoff branch, with its files" "$(cat "$OUT")" "$h changed"
is "push command: it's on the remote" "$(git -C "$tmp/remotes/o/app.git" rev-parse "refs/heads/$h")" "$sha"
is "push command: nothing left here" "$(whole)" "$before"
is "push command: checkout hooks don't run" "$([[ -e $tmp/checkout-hook ]] && echo ran)" ""; rm "$c/.git/hooks/post-checkout"
mypush 'exit 0'; sleep 1; park; is "push command that pushed nothing: exit" "$rc" 1; has "push command that pushed nothing: says so" "isn't on origin"
mypush 'echo refused; exit 1'; sleep 1; park
is "push command refused: exit" "$rc" 1; has "push command refused: shows why" '^refused$'; is "push command refused: nothing left here" "$(whole)" "$before"
mypush 'git commit -q --allow-empty -m extra; git push -q origin HEAD'; sleep 1; park
is "push command that adds a commit: exit" "$rc" 1; has "push command that adds a commit: says where it is" 'is on origin, but at'
has "push command that adds a commit: the branch is named" 'was left here'
git -C "$c" for-each-ref --format='%(refname:lstrip=2)' refs/heads/handoff | while read -r b; do git -C "$c" branch -q -D "$b"; done
park --remote other; is "push command: not with another remote" "$rc" 2
git -C "$c" remote add other "$app"; before=$(whole); n=$(remote_branches); rm -f "$OUT"
park --remote other; is "push command: not with another remote that exists" "$rc $(remote_branches)" "2 $n"; has "push command: says why" 'pushes to origin'
git config --global filter.bad.smudge false; git config --global filter.bad.clean cat; git config --global filter.bad.required true
echo 'a filter=bad' >"$c/.git/info/attributes"; sleep 1; park
is "push command: files that can't be checked out: exit" "$rc" 1; is "push command: files that can't be checked out: nothing left here" "$(whole)" "$before"
rm "$c/.git/info/attributes"
# shellcheck disable=SC2016
mypush 'echo $$ >"$OUT"; sleep 60; git push -q origin HEAD'; rm -f "$OUT"; n=$(remote_branches); sleep 1
(cd "$c" && exec "$sh" "$S/park.sh" --again >"$tmp/killed" 2>&1) & p=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [[ ! -s $OUT ]] || break; sleep 0.5; done
kill -TERM "$p"; wait "$p"; rc=$?; out=$(cat "$tmp/killed")
is "stopped while pushing: exit" "$rc" 143; has "stopped while pushing: says to check" 'check origin for handoff/'
is "stopped while pushing: so has the command" "$(kill -0 "$(cat "$OUT")" 2>/dev/null && echo running)" ""
is "stopped while pushing: nothing left here, nothing pushed" "$(whole) $(remote_branches)" "$before $n"
# One stopped by the terminal (it asked for a password), and one that won't stop: park.sh still ends, and so do they
# shellcheck disable=SC2016
for how in 'kill -STOP $$' 'trap "" TERM'; do
  mypush 'echo $$ >"$OUT"; '"$how"'; sleep 60; git push -q origin HEAD'; rm -f "$OUT"; n=$(remote_branches); sleep 1
  (cd "$c" && exec "$sh" "$S/park.sh" --again >"$tmp/killed" 2>&1) & p=$!
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [[ ! -s $OUT ]] || break; sleep 0.5; done
  sleep 1; kill -TERM "$p"
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do kill -0 "$p" 2>/dev/null || break; sleep 1; done
  is "stopped, command '$how': ends" "$(kill -0 "$p" 2>/dev/null && echo running)" ""
  kill -KILL "$p" 2>/dev/null; wait "$p"; is "stopped, command '$how': exit" "$?" 143
  is "stopped, command '$how': so has the command" "$(kill -0 "$(cat "$OUT")" 2>/dev/null && echo running)" ""
  is "stopped, command '$how': nothing left here, nothing pushed" "$(whole) $(remote_branches)" "$before $n"
done
git -C "$c" remote remove other; git config --global --unset moveto.pushCommand
# git push itself: bash waits for it, so it lands, and the message has to say so
before=$(whole); rm -f "$OUT"; mkdir -p "$c/.git/hooks"
printf '#!/bin/sh\necho started >"%s"\nsleep 3\n' "$OUT" >"$c/.git/hooks/pre-push"; chmod +x "$c/.git/hooks/pre-push"
(cd "$c" && exec "$sh" "$S/park.sh" --again >"$tmp/killed" 2>&1) & p=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [[ ! -s $OUT ]] || break; sleep 0.5; done
kill -TERM "$p"; wait "$p"; rc=$?; out=$(cat "$tmp/killed"); rm "$c/.git/hooks/pre-push"
is "stopped during git push: exit" "$rc" 143; has "stopped during git push: says to check" 'check origin for handoff/'
is "stopped during git push: nothing left here" "$(whole)" "$before"

echo "# what can't be parked"
printf '#!/bin/sh\necho no thanks >&2\nexit 1\n' >"$tmp/remotes/o/app.git/hooks/pre-receive"; chmod +x "$tmp/remotes/o/app.git/hooks/pre-receive"
before=$(state); sleep 1; park; is "push refused: exit" "$rc" 1; has "push refused: says so" 'NOT parked: the push failed'
is "push refused: nothing changed here" "$(state)" "$before"; rm "$tmp/remotes/o/app.git/hooks/pre-receive"
park --remote nope; is "no such remote" "$rc" 2
park --handoff "$tmp/none.md"; is "no handoff file" "$rc" 2
: >"$c/.git/MERGE_HEAD"; park; is "during a merge" "$rc" 2; rm "$c/.git/MERGE_HEAD"
git init -q "$tmp/empty"; out=$(cd "$tmp/empty" && "$sh" "$S/park.sh" 2>&1); is "no commits yet" $? 2
git -C "$c" stash -q; localonly "$c"; has "local-only: a stash" '^stash .*1$'; git -C "$c" stash pop -q
git clone -q --bare "$app" "$tmp/bare.git" 2>/dev/null; git -C "$tmp/bare.git" worktree add -q "$tmp/barewt" main 2>/dev/null
echo s >"$tmp/barewt/a"; git -C "$tmp/barewt" stash -q; localonly "$tmp/barewt"; is "local-only: a stash in a bare clone: exit" "$rc" 1
has "local-only: a stash in a bare clone" '^stash .*/bare\.git  1$'
echo broken >"$tmp/bare.git/refs/stash"; localonly "$tmp/barewt"; has "local-only: stashes it can't read" "^WARN .*stashes couldn't be read"
git -C "$c" worktree add -q --detach "$tmp/wt" 2>/dev/null; echo w >"$tmp/wt/w"
localonly "$c"; has "local-only: another worktree" '^dirty .*/wt  detached  1 file'
out=$(cd "$tmp/wt" && "$sh" "$S/park.sh" 2>&1); is "a detached worktree: parked" $? 0; has "a detached worktree: its name" '^parked handoff/detached-'
mkdir -p "$tmp/none" "$tmp/deep/org" "$tmp/home"
localonly "$tmp/none"; is "local-only: no repository there" "$rc" 1; has "local-only: says so" '^WARN .*no repository'
mkdir "$tmp/none/shut"; chmod 000 "$tmp/none/shut"
if [[ $(id -u) != 0 ]]; then localonly "$tmp/none" "$c"; has "local-only: a folder it can't look in" "^WARN .*couldn't be looked in"; fi
chmod 700 "$tmp/none/shut"
git clone -q "$app" "$tmp/deep/org/app" 2>/dev/null; echo d >"$tmp/deep/org/app/d"; localonly "$tmp/deep"; has "local-only: a clone further down" '^dirty .*/deep/org/app '
git clone -q "$app" "$tmp/home" 2>/dev/null; echo code >"$tmp/home/.git/info/exclude"; git clone -q "$app" "$tmp/home/code/app" 2>/dev/null; echo d >"$tmp/home/code/app/d"
localonly "$tmp/home"; has "local-only: a clone inside a repository" '^dirty .*/home/code/app '
git clone -q "$REMOTES/o/app.git" "$tmp/samedisk" 2>/dev/null; localonly "$tmp/samedisk"; has "local-only: a remote on this disk is no remote" '^no-remote '
git -C "$c" remote remove origin; localonly "$c"; has "local-only: no remote" '^no-remote '
localonly; is "local-only: usage" "$rc" 2

echo; if [[ $fails == 0 ]]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
