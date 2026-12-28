#!/usr/bin/env bash
# Set the version everywhere it's written, for a version pull request: tools/set-version.sh X.Y.Z
set -euo pipefail
cd "$(dirname "$0")/.."
v=${1:-}
[[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "usage: tools/set-version.sh X.Y.Z" >&2; exit 2; }
echo "$v" >VERSION
V=$v perl -pi -e 's/("version": ")[^"]*/$1$ENV{V}/' plugin/.claude-plugin/plugin.json
V=$v perl -pi -e 's/("ref": "v)[^"]*/$1$ENV{V}/' .claude-plugin/marketplace.json
tools/check-version.sh
