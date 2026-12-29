#!/usr/bin/env bash
# PostToolUse on the edit tools: if edit-guard.sh asked and the edit happened, the person accepted to
# edit this repository directly in this session.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
dir=$(state_dir) && [ -n "$dir" ] || exit 0
ls "$dir"/asked-* >/dev/null 2>&1 || exit 0
repo=$(edited_repo "$input")
[ -n "$repo" ] || exit 0
session=$(json_field "$input" session_id)
asked=$(session_file "$dir" asked "$session" "$repo")
[ -f "$asked" ] || exit 0
mv -f "$asked" "$(session_file "$dir" direct "$session" "$repo")" 2>/dev/null
exit 0
