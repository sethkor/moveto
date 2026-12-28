#!/usr/bin/env bash
# The version is in three places, and they have to agree: VERSION, plugin.json, and the tag marketplace.json installs
# from. CI runs this on every change:
#
#   tools/check-version.sh [BASE]
#
# With BASE (a commit), a changed version must also be above BASE's and above every release tag here. Such a change, made
# with tools/set-version.sh, is a version pull request: the release that follows its merge.
set -euo pipefail
cd "$(dirname "$0")/.."
die() { echo "check-version: $*" >&2; exit 1; }
above() { [[ $1 != "$2" && $(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1) == "$1" ]]; }

v=$(cat VERSION)
[[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "VERSION is '$v', not X.Y.Z"
p=$(jq -r .version plugin/.claude-plugin/plugin.json)
[[ $p == "$v" ]] || die "plugin.json says $p, VERSION says $v: use tools/set-version.sh"
r=$(jq -r '.plugins[0].source.ref' .claude-plugin/marketplace.json)
[[ $r == "v$v" ]] || die "marketplace.json installs $r, VERSION says $v: use tools/set-version.sh"
cmp -s LICENSE plugin/LICENSE || die "plugin/LICENSE isn't a copy of LICENSE"

if [[ -n ${1:-} ]] && old=$(git show "$1:VERSION" 2>/dev/null) && [[ $old != "$v" ]]; then
  above "$v" "$old" || die "$v isn't above $old"
  last=$(git tag -l 'v*' --sort=-v:refname | head -1)
  [[ -z $last ]] || above "v$v" "$last" || die "$v isn't above the last release, $last"
  echo "check-version: a version pull request, $old to $v"
else echo "check-version: $v everywhere"; fi
