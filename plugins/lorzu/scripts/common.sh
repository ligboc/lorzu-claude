#!/usr/bin/env bash
# Common functions of the scripts for organizations that work with the folder (no linked GitHub). The
# commands run them; the hooks never do. Text from Lorzu, folder names and remotes are data: nothing is
# evaluated, and what git, gh and curl say is never printed as it is, because it may carry credentials.

# shellcheck source=../hooks/lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../hooks/lib.sh"

# The folder is the one given, not the one of a git command that may be running this.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_NAMESPACE GIT_PREFIX CDPATH
# Never wait for someone to type.
export GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never

WORK=""
cleanup() { [ -z "$WORK" ] || rm -rf "$WORK"; }

# work_folder makes a private temporary folder in WORK. It goes away with the script, however it ends.
work_folder() {
  trap cleanup EXIT
  trap 'exit 130' HUP INT TERM
  WORK=$(mktemp -d "${TMPDIR:-/tmp}/lorzu.XXXXXX") && [ -d "$WORK" ]
}

# in_repo runs git in the repository REPO without taking locks that a git of the person may need.
in_repo() { git --no-optional-locks -C "$REPO" "$@"; }

# bare_view makes in WORK an empty repository that borrows the objects of REPO, and nothing else of it:
# not its attributes, configuration, hooks or replacements. Read there, a commit is exactly what it has.
bare_view() {
  local objects
  objects=$(cd "$REPO" && cd "$(git rev-parse --git-path objects)" && pwd -P) 2>/dev/null || return 1
  set -- git init -q --bare --template=
  [ "${#COMMIT}" -ne 64 ] || set -- "$@" --object-format=sha256
  view_env "$@" "$WORK/view" >/dev/null 2>&1 || return 1
  mkdir -p "$WORK/view/info" "$WORK/view/objects/info" || return 1
  printf '%s\n' "$objects" >"$WORK/view/objects/info/alternates"
  # Not even attributes that git or the person has for every repository.
  printf '* -export-ignore -export-subst -text -ident -filter -working-tree-encoding !diff\n' >"$WORK/view/info/attributes"
}

view_env() { env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1 "$@"; }

in_view() { view_env git --git-dir="$WORK/view" -c core.autocrlf=false -c core.attributesFile=/dev/null "$@"; }

# patch_text base, commit: the change between two commits, the same for any configuration of the person.
patch_text() { in_view diff --binary --no-color --no-ext-diff --no-textconv "$1" "$2" --; }

# valid_name: owner/name as Lorzu accepts it.
valid_name() {
  valid_repo "$1" || return 1
  local part
  for part in "${1%%/*}" "${1#*/}"; do
    case "$part" in .|..) return 1 ;; esac
    [ "${#part}" -le 100 ] || return 1
  done
}

# repo_name prints the name of REPO for Lorzu: owner/name of its origin, or local/<folder>.
repo_name() {
  local name common
  name=$(cd "$REPO" && repo_slug)
  if ! valid_name "$name"; then
    # A linked worktree has the name of its repository.
    common=$(common_dir)
    case "$common" in */.git) name=${common%/.git} ;; *) name=$REPO ;; esac
    name=$(printf '%s' "${name##*/}" | tr -c 'A-Za-z0-9._-' '-' | cut -c1-100)
    case "$name" in ''|.|..) name=repo ;; esac
    name="local/$name"
  fi
  printf '%s' "$name"
}

common_dir() { (cd "$REPO" && cd "$(git rev-parse --git-common-dir)" && pwd -P) 2>/dev/null; }

commit_of() { in_repo rev-parse --verify --quiet "$1^{commit}" 2>/dev/null; }

valid_branch() {
  case "$1" in ''|-*) return 1 ;; esac
  git check-ref-format "refs/heads/$1" 2>/dev/null
}

# uncommitted: REPO has changes, or new files, that are in no commit.
uncommitted() {
  [ -n "$(in_repo -c core.fsmonitor=false status --porcelain --untracked-files=normal 2>/dev/null | head -n 1)" ]
}

usage() { printf 'usage: %s\n' "$1" >&2; exit 2; }

# stop ends without having done it: a word for the reason and what happened.
stop() { printf 'stopped %s\n%s\n' "$1" "$2"; exit 1; }
