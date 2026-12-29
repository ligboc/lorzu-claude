#!/usr/bin/env bash
# PreToolUse on the edit tools: in a repository enabled in Lorzu, asks the person before a direct edit.
# Quiet whenever something is missing, and while a task of Lorzu is being coded. It is a help, not a
# security control. It runs before every edit: the cheap checks go first.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
dir=$(state_dir) && [ -n "$dir" ] || exit 0
ls "$dir"/ws-* >/dev/null 2>&1 || exit 0
repo=$(edited_repo "$input")
[ -n "$repo" ] || exit 0
session=$(json_field "$input" session_id)
asked=$(session_file "$dir" asked "$session" "$repo")

ask=1
workspace_load "$dir" "$repo"
case "$WS_MODE" in full|client_model) ;; *) ask=0 ;; esac
[ "$WS_ENABLED" = yes ] || ask=0
[ ! -f "$(session_file "$dir" direct "$session" "$repo")" ] || ask=0
if [ "$ask" = 1 ]; then
  task=$(cat "$(session_file "$dir" task "$session" "$repo")" 2>/dev/null)
  fresh "$task" "$TASK_TTL" && ask=0
fi

if [ "$ask" = 0 ]; then
  # This edit goes through without asking: it must not count as an accepted question.
  rm -f "$asked" 2>/dev/null
  exit 0
fi
: >"$asked" 2>/dev/null
decide ask "Lorzu: $repo is enabled in Lorzu. Edit it directly anyway? If you accept, you will not be asked again in this session for this repository. If you prefer to go through Lorzu, reject this and use /lorzu:request."
