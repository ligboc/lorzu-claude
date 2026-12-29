#!/usr/bin/env bash
# Prints the patch that a task delivers when Lorzu has no linked GitHub: everything committed in a folder
# since the base commit. It is `git diff --binary` without what the person's configuration could change, so
# that open-pr.sh can check later that the branch still has that change. It changes nothing.
# usage: make-patch.sh <folder> <base_sha>
set -u
# shellcheck source=common.sh
. "$(cd "$(dirname "$0")" && pwd)/common.sh"

[ $# -eq 2 ] || usage "make-patch.sh <folder> <base_sha>"
REPO=$1
valid_sha "$2" && [ "$(commit_of "$2")" = "$2" ] || { printf 'that base commit is not in this repository\n' >&2; exit 2; }
COMMIT=$(commit_of HEAD) || exit 2
if ! in_repo merge-base --is-ancestor "$2" "$COMMIT" 2>/dev/null; then
  printf 'the branch that is checked out does not start from that base commit\n' >&2
  exit 1
fi
if uncommitted; then
  printf 'there are changes without a commit: commit what belongs to the task first, and remove the rest\n' >&2
  exit 1
fi
work_folder && bare_view && patch_text "$2" "$COMMIT" 2>/dev/null || { printf 'the patch could not be made\n' >&2; exit 1; }
