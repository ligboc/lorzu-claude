#!/usr/bin/env bash
# SessionStart: asks Claude to call get_workspace for this repository and, when the mode is already
# known, gives the instructions of that mode. With an unknown mode they are neutral: workspace.sh gives
# the rest when the answer arrives. No network: the MCP server is called with the login of the person.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
cwd=$(json_field "$input" cwd)
[ -n "$cwd" ] && cd "$cwd" 2>/dev/null

repo=$(repo_slug)
call="get_workspace with no repo"
[ -z "$repo" ] || call="get_workspace with repo=\"$repo\""

msg="Lorzu plugin: if the lorzu MCP server offers the tool get_workspace, call $call before you start working: it says how Lorzu works in this organization, and more instructions may follow its answer. If its waiting_for_person is above zero, tell the person in one line which of their requests wait and for what (/lorzu:status shows them); do not resume any unless they ask. If the server does not offer it, ignore this. If the Lorzu tools ask for login, tell the person to run /mcp and authenticate Lorzu."

if dir=$(state_dir) && [ -n "$dir" ]; then
  workspace_load "$dir" "$(here)"
  [ -z "$WS_MODE" ] || msg="$msg $(mode_msg "$WS_MODE" "$repo" "$WS_ENABLED" "$WS_SOURCE")"
  if [ "$WS_MODE" = client_model ] && pending_due; then
    msg="$msg $(pending_msg)"
  fi
fi

context SessionStart "$msg"
