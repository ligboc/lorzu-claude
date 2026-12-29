#!/usr/bin/env bash
# Prints the repositories of the current folder: the one it is in or, outside a repository, its direct
# children that are one. It changes nothing and uses no network.
set -u
# shellcheck source=common.sh
. "$(cd "$(dirname "$0")" && pwd)/common.sh"

# base sets BRANCH and COMMIT, the point a change starts from: the default branch as it is in the remote,
# or here, or the commit that is checked out.
base() {
  local main ref
  main=$(cd "$REPO" && default_branch)
  for ref in "$main" master; do
    BRANCH=$ref
    COMMIT=$(commit_of "refs/remotes/origin/$ref") && return
    COMMIT=$(commit_of "refs/heads/$ref") && return
  done
  BRANCH=$(in_repo symbolic-ref --quiet --short HEAD 2>/dev/null) || BRANCH=$main
  COMMIT=$(commit_of HEAD) || COMMIT=none
}

show() {
  local changes=no
  base
  ! uncommitted || changes=yes
  [ "$found" = 0 ] || printf '\n'
  found=$((found + 1))
  printf 'repo: %s\npath: %s\nbase_branch: %s\nbase_sha: %s\nuncommitted_changes: %s\n' "$(repo_name)" "$REPO" "$BRANCH" "$COMMIT" "$changes"
}

found=0
if REPO=$(git rev-parse --show-toplevel 2>/dev/null) && [ -n "$REPO" ]; then
  show
  exit 0
fi

# Two rounds: a linked worktree only counts when its repository is not here too.
here=$(pwd -P)
seen="
"
for round in repository worktree; do
  for dir in "$here"/*/; do
    REPO=${dir%/}
    [ -e "$REPO/.git" ] && [ ! -L "$REPO" ] || continue
    case "$REPO" in *[[:cntrl:]]*) continue ;; esac # it could not be told apart from another line
    prefix=$(git -C "$REPO" rev-parse --show-prefix 2>/dev/null) && [ -z "$prefix" ] || continue
    if [ -d "$REPO/.git" ]; then kind=repository; else kind=worktree; fi
    [ "$kind" = "$round" ] || continue
    common=$(common_dir)
    case "$seen" in *"
$common
"*) continue ;; esac
    seen="$seen$common
"
    show
  done
done
[ "$found" -gt 0 ] || printf 'none\n'
