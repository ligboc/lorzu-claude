#!/usr/bin/env bash
# PostToolUse on get_workspace: remembers the mode, whether the repository is enabled and where
# the code comes from, and gives Claude the instructions of that mode. Anything unexpected is ignored.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
[ "$(lorzu_tool "$input")" = get_workspace ] || exit 0
cwd=$(json_field "$input" cwd)
[ -n "$cwd" ] && cd "$cwd" 2>/dev/null

text=$(response_text "$input" mode)
mode=$(line_value "$text" mode)
valid_mode "$mode" || exit 0
enabled=$(line_value "$text" repo_enabled)
case "$enabled" in yes|no) ;; *) enabled=unknown ;; esac
# An older Lorzu does not say it: the code comes from the linked GitHub, as always.
source=$(line_value "$text" code_source)
[ "$source" = folder ] && [ "$mode" != storage ] || source=linked

repo=$(json_field "$input" tool_input.repo | tr -d ' \t\r\n')
if [ -n "$repo" ]; then
  valid_repo "$repo" || exit 0
  where=$repo
else
  # Asked without a repository: worth remembering only outside one.
  enabled=unknown
  where=""
  [ -n "$(repo_slug)" ] || where=$(here)
fi
dir=$(state_dir) || dir=""
[ -z "$dir" ] || [ -z "$where" ] || workspace_save "$dir" "$where" "$mode" "$enabled" "$source"

msg=$(mode_msg "$mode" "$repo" "$enabled" "$source")
if [ "$mode" = client_model ] && pending_due; then
  msg="$msg $(pending_msg)"
fi
context PostToolUse "$msg"
