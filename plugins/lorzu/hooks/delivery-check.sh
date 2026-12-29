#!/usr/bin/env bash
# PreToolUse on submit_task: stops a delivery whose added lines look like they carry a secret. It names
# the files, never the value. The first time it denies; the same findings again ask the person (it may
# be a false alarm); a subagent always gets a deny.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"
# shellcheck source=secrets.sh
. "$DIR/secrets.sh"

input=$(cat || true)
[ "$(lorzu_tool "$input")" = submit_task ] || exit 0

# delivered prints the diff that would be delivered.
delivered() {
  local branch ref main patch
  patch=$(json_field "$input" tool_input.patch)
  if [ -n "$patch" ]; then
    printf '%s\n' "$patch"
    return
  fi
  branch=$(json_field "$input" tool_input.branch)
  [ -n "$branch" ] || return 0
  cwd=$(json_field "$input" cwd)
  [ -z "$cwd" ] || cd "$cwd" 2>/dev/null || return 0
  main=$(default_branch)
  # What was pushed first: it is what Lorzu will read.
  for ref in "refs/remotes/origin/$branch" "refs/heads/$branch"; do
    git rev-parse --verify --quiet "$ref^{commit}" >/dev/null 2>&1 || continue
    # Every commit since the default branch, not only the result: what a later commit removes is still
    # in the branch. Without a default branch here, since any other branch of the remote.
    if git rev-parse --verify --quiet "refs/remotes/origin/$main^{commit}" >/dev/null 2>&1; then
      set -- "refs/remotes/origin/$main"
    elif git rev-parse --verify --quiet "refs/heads/$main^{commit}" >/dev/null 2>&1; then
      set -- "refs/heads/$main"
    else
      set -- "--exclude=origin/$branch" --exclude=origin/HEAD --remotes=origin
    fi
    git log -p --format= --no-color --no-ext-diff --no-textconv --text --unified=0 --src-prefix=a/ --dst-prefix=b/ "$ref" --not "$@" -- 2>/dev/null
    return 0
  done
}

found=$(delivered | secret_lines)
[ -n "$found" ] || exit 0
files=$(secret_files "$found")

if in_subagent "$input"; then
  decide deny "Lorzu: this delivery was stopped. These files seem to add a secret (a key, token or password): $files. Do not try again: return this message to the main conversation, naming the files and never the value."
  exit 0
fi

digest=$(digest "$found")
state=""
if dir=$(state_dir) && [ -n "$dir" ]; then
  state=$(session_file "$dir" secret "$(json_field "$input" session_id)")
fi
if [ -n "$state" ] && [ "$(cat "$state" 2>/dev/null)" = "$digest" ]; then
  decide ask "Lorzu: these files still seem to add a secret (a key, token or password): $files. Deliver anyway? Accept only if you checked that it is a false alarm."
  exit 0
fi
[ -z "$state" ] || printf '%s' "$digest" >"$state" 2>/dev/null
decide deny "Lorzu: this delivery was stopped. These files seem to add a secret (a key, token or password): $files. Take it out of the change and of the branch's commits (a later commit that removes it is not enough), and deliver again; a real one that was pushed must also be replaced. If it is a false alarm, tell the person which files and submit the same change again: they will be asked. Never repeat the value."
