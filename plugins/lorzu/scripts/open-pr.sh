#!/usr/bin/env bash
# Publishes a change that Lorzu already reviewed: pushes its branch and opens its pull request, with the
# git and gh access of the person. Only that branch, only the change that was delivered, never by force. It
# does not merge, switch branches or change files.
# usage: open-pr.sh <task_id> <folder> <branch> <base_branch> <draft yes|no> <title> <body_file> [pull_request]
#
# The first line it prints is the result:
#   pull_request <url>      published
#   on_computer <reason>    it could not be published (no_permission, not_on_github or other)
#   stopped <reason>        not tried: something has to be looked at first
set -u
# shellcheck source=common.sh
. "$(cd "$(dirname "$0")" && pwd)/common.sh"
# shellcheck source=../hooks/secrets.sh
. "$PLUGIN_ROOT/hooks/secrets.sh"

[ $# -eq 7 ] || [ $# -eq 8 ] || usage "open-pr.sh <task_id> <folder> <branch> <base_branch> <draft yes|no> <title> <body_file> [pull_request]"
task=$1 REPO=$2 branch=$3 base=$4 draft=$5 title=$6 body=$7 known=${8:-}
valid_branch "$branch" || usage "the branch has no valid name"
[ -z "$base" ] || valid_branch "$base" || usage "the base branch has no valid name"
case "$draft" in yes|no) ;; *) usage "draft is yes or no" ;; esac
[ -n "$title" ] && [ -f "$body" ] && [ -r "$body" ] || usage "the title or the file with the body is missing"
in_repo rev-parse --git-dir >/dev/null 2>&1 || usage "that folder is not a repository"

# keep: the change stays on this computer. $2 is what the person needs to know.
pushed=no
keep() { printf 'on_computer %s\npushed: %s\n%s\n' "$1" "$pushed" "$2"; exit 0; }

# --- The same change that was reviewed ---

COMMIT=$(commit_of "refs/heads/$branch") || stop no_branch "The branch $branch is not in this repository."
dir=$(state_dir) && delivery_load "$dir" "$task" || DL_BASE=""
[ -n "${DL_BASE:-}" ] && [ -n "$DL_PATCH" ] ||
  stop not_verified "There is no record on this computer of what was delivered for this task, so it cannot be checked that the branch still has the change Lorzu reviewed."
name=$(repo_name)
[ "$DL_TARGET" = "$(target_digest "$name" "$branch")" ] || stop other_task "This task was not claimed for the branch $branch of $name."
[ "$(commit_of "$DL_BASE")" = "$DL_BASE" ] && in_repo merge-base --is-ancestor "$DL_BASE" "$COMMIT" 2>/dev/null ||
  stop changed "The branch no longer starts from the commit of the task."
work_folder && bare_view && patch=$(patch_text "$DL_BASE" "$COMMIT" 2>/dev/null) || stop not_verified "The change of the branch could not be read."
# The patch may also have been made with a plain git diff.
[ "$(digest "$patch")" = "$DL_PATCH" ] ||
  [ "$(digest "$(in_repo diff --binary --no-color --no-ext-diff --no-textconv "$DL_BASE" "$COMMIT" -- 2>/dev/null)")" = "$DL_PATCH" ] ||
  stop changed "The change in the branch is not the one that Lorzu reviewed."

# --- Where it goes ---

# on_github: the address is of github.com, also through an alias of the ssh configuration.
on_github() {
  local host=$1
  case "$host" in
    http://*|https://*|ssh://*) host=${host#*://}; host=${host%%/*}; host=${host##*@}; host=${host%%:*} ;;
    *@*:*) host=${host%%:*}; host=${host##*@} ;;
    *) return 1 ;;
  esac
  case "$(lower "$host")" in github.com|www.github.com|ssh.github.com) return 0 ;; esac
  case "$1" in http*) return 1 ;; esac
  case "$host" in ''|-*|*[!A-Za-z0-9._-]*) return 1 ;; esac
  case "$(ssh -G "$host" </dev/null 2>/dev/null | awk '$1 == "hostname" { print tolower($2); exit }')" in
    github.com|ssh.github.com) return 0 ;;
  esac
  return 1
}

to=$(in_repo remote get-url --push origin 2>/dev/null) || to=""
on_github "$(in_repo remote get-url origin 2>/dev/null)" && on_github "$to" ||
  keep not_on_github "The repository has no origin in GitHub."
to=${to%.git}; to=${to##*[:@]}
case "$(lower "/$to")" in
  */"$(lower "$name")") ;;
  *) keep other "This repository pushes to another one, not to $name." ;;
esac

if [ -z "$base" ]; then
  base=$(cd "$REPO" && default_branch)
fi
[ "$branch" != "$base" ] && [ "$branch" != "$(cd "$REPO" && default_branch)" ] ||
  stop default_branch "$branch is the branch that the pull request goes to: nothing is pushed to it."

# What the branch has below the task has to be in GitHub already: a push would publish it too.
[ -z "$(in_repo rev-list -n 1 "$DL_BASE" --not --remotes=origin 2>/dev/null || echo unknown)" ] ||
  keep other "The change starts from commits that are only on this computer, and publishing it would publish them too. The person can push those first."

# The review reads the final change. A secret that one commit adds and another removes would still go out.
# commit_secrets leaves in $WORK/found, sorted, what looks like a secret in each commit to publish. It fails
# if any of them could not be read: an incomplete search says nothing.
commit_secrets() {
  local commit parents parent first
  in_view log -p --no-merges --format= --no-color --no-ext-diff --no-textconv --text --unified=0 \
    "$DL_BASE..$COMMIT" -- >"$WORK/log" 2>/dev/null || return 1
  secret_lines <"$WORK/log" >"$WORK/found" || return 1
  # Of a merge, only what comes from none of its parents: what a parent brings is in its own commit, or was
  # there before the task.
  in_view rev-list --merges --parents "$DL_BASE..$COMMIT" -- >"$WORK/merges" 2>/dev/null || return 1
  while read -r commit parents; do
    first=yes
    for parent in $parents; do
      in_view diff --no-color --no-ext-diff --no-textconv --text --unified=0 "$parent" "$commit" -- \
        >"$WORK/diff" 2>/dev/null || return 1
      secret_lines <"$WORK/diff" >"$WORK/added" || return 1
      if [ "$first" = no ]; then
        comm -12 "$WORK/common" "$WORK/added" >"$WORK/both" && mv "$WORK/both" "$WORK/added" || return 1
      fi
      mv "$WORK/added" "$WORK/common" || return 1
      first=no
    done
    cat "$WORK/common" >>"$WORK/found" || return 1
  done <"$WORK/merges" || return 1
  sort -u -o "$WORK/found" "$WORK/found"
}
commit_secrets ||
  stop not_scanned "Not all the commits that would be published could be read, so the search for secrets was not completed. An incomplete clone (shallow or partial) can cause it. Nothing was pushed and the pull request was not opened."
extra=$(comm -13 <(printf '%s\n' "$patch" | secret_lines) "$WORK/found")
[ -z "$extra" ] || stop secret "A commit of the branch adds what seems a secret (a key, token or password) and another one removes it: $(secret_files "$extra"). Nothing was pushed."

# --- GitHub ---

export GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1 GH_SPINNER_DISABLED=1 NO_COLOR=1
export GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=60
unset GH_DEBUG DEBUG GH_REPO GH_FORCE_TTY GIT_TRACE GIT_CURL_VERBOSE GIT_TRACE_CURL

pr_url() { grep -Eo 'https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/pull/[0-9]+' "$1" 2>/dev/null | tail -n 1; }

# find_pr sets FOUND to the open pull request of the branch, "" if there is none. Not one of a fork that
# has a branch with the same name.
find_pr() {
  FOUND=""
  gh pr list --repo "github.com/$name" --head "$branch" --state open --json url,isCrossRepository \
    --jq '.[] | select(.isCrossRepository | not) | .url' </dev/null >"$WORK/out" 2>"$WORK/err" || return 1
  FOUND=$(pr_url "$WORK/out")
}

denied() {
  grep -Eiq 'permission|denied|forbidden|HTTP 40[134]|error: 40[13]|repository .*not found|not accessible|could not resolve to a repository|must be a collaborator|write access|authentication failed|could not read (username|password)|protected branch|GH0(06|13)|refusing to allow|SAML' "$1"
}

if [ -n "$known" ]; then
  printf '%s\n' "$known" >"$WORK/known"
  known=$(pr_url "$WORK/known")
fi
FOUND=""
gh_works=no
if command -v gh >/dev/null 2>&1; then
  if find_pr; then
    gh_works=yes
  elif ! gh auth status --hostname github.com </dev/null >/dev/null 2>&1; then
    why="gh has no session in GitHub (gh auth login)."
  elif denied "$WORK/err"; then
    [ -n "$known" ] || keep no_permission "The person's account has no access to $name in GitHub."
  else
    why="GitHub did not answer to gh."
  fi
else
  why="gh, GitHub's command, is not installed."
fi
# Without gh a new pull request cannot be opened; one that exists is updated with the push alone.
[ "$gh_works" = yes ] || [ -n "$known" ] || keep other "$why"

# The exact commit that was checked, only to that branch, without a plus sign or --force.
if ! in_repo push --no-follow-tags --recurse-submodules=no origin "$COMMIT:refs/heads/$branch" </dev/null >"$WORK/out" 2>&1; then
  if grep -Eq 'non-fast-forward|fetch first|stale info' "$WORK/out"; then
    keep other "The branch $branch in GitHub has other commits, and it is never pushed by force."
  elif denied "$WORK/out"; then
    keep no_permission "The person's account cannot push to $name."
  fi
  keep other "git could not push the branch (the connection, or a hook of the repository)."
fi
pushed=yes

done_with() { printf 'pull_request %s\n' "$1"; exit 0; }

[ -z "$FOUND" ] || done_with "$FOUND"
[ "$gh_works" = yes ] || done_with "$known"
set -- --repo "github.com/$name" --head "$branch" --base "$base" --title "$title" --body-file "$body"
[ "$draft" = no ] || set -- "$@" --draft
if gh pr create "$@" </dev/null >"$WORK/out" 2>"$WORK/create"; then
  url=$(pr_url "$WORK/out")
  [ -z "$url" ] || done_with "$url"
fi
# It may have been created even so, or by someone else meanwhile.
if find_pr && [ -n "$FOUND" ]; then done_with "$FOUND"; fi
if grep -Eiq 'draft' "$WORK/create"; then
  keep other "GitHub does not allow draft pull requests in $name. The branch is in GitHub; the person can open it."
elif denied "$WORK/create"; then
  keep no_permission "The branch is in GitHub, but the person's account cannot open pull requests in $name."
fi
keep other "The branch is in GitHub, but the pull request could not be opened (is $base there?)."
