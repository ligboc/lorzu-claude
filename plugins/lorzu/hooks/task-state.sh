#!/usr/bin/env bash
# PostToolUse on claim_next_task and submit_task: while a claimed task is being coded, edit-guard.sh
# does not ask in its repository. A delivery renews the time: the review can send the task back. It also
# keeps a digest of each delivered patch: open-pr.sh publishes only that change.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
tool=$(lorzu_tool "$input")
dir=$(state_dir) && [ -n "$dir" ] || exit 0
session=$(json_field "$input" session_id)

case "$tool" in
  claim_next_task)
    # Only a real claim starts with task_id; a model call starts with call_id.
    text=$(response_text "$input" task_id | head -n 8)
    [ -n "$text" ] || exit 0
    repo=$(line_value "$text" repo)
    valid_repo "$repo" || exit 0
    now >"$(session_file "$dir" task "$session" "$repo")" 2>/dev/null
    base=$(line_value "$text" base_sha)
    if valid_sha "$base"; then
      printf '%s %s\n' "$base" "$(target_digest "$repo" "$(line_value "$text" branch)")" \
        >"$(delivery_file "$dir" "$(line_value "$text" task_id)")" 2>/dev/null
    fi
    ;;
  submit_task)
    patch=$(json_field "$input" tool_input.patch exact)
    id=$(json_field "$input" tool_input.task_id)
    # A delivery that Lorzu refused is not what it reviews.
    if [ -n "$patch" ] && [ "$(json_field "$input" tool_response.isError)" != true ]; then
      delivery_load "$dir" "$id"
      [ -z "$DL_BASE" ] || printf '%s %s %s\n' "$DL_BASE" "$DL_TARGET" "$(digest "$patch")" >"$(delivery_file "$dir" "$id")" 2>/dev/null
    fi
    # With the pull request open the task is over.
    case "$(json_field "$input" tool_response)$(printf '%s' "$input" | json_scan tool_response 1)" in
      *github.com/*/pull/[0-9]*) over=1 ;;
      *) over=0 ;;
    esac
    for f in "$(session_file "$dir" task "$session")"-*; do
      [ -f "$f" ] || continue
      if [ "$over" = 1 ]; then rm -f "$f" 2>/dev/null; continue; fi
      if fresh "$(cat "$f" 2>/dev/null)" "$TASK_TTL"; then now >"$f" 2>/dev/null; fi
    done
    ;;
esac
exit 0
