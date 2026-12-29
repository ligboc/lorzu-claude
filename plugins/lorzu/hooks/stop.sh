#!/usr/bin/env bash
# Stop: cuando el trabajo cambió el repo (commits o archivos), le pide a Claude una sola vez por
# cambio que deje en Lorzu lo durable que aprendió (kb_note). Solo en modo almacenamiento (los otros
# no ofrecen kb_note). Fuera de git, o si ya lo pidió para este estado del repo, no hace nada. Sin red.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
# Si Claude ya está terminando por un Stop anterior, no se vuelve a bloquear.
[ "$(json_field "$input" stop_hook_active)" = "true" ] && exit 0
cwd=$(json_field "$input" cwd)
[ -n "$cwd" ] && cd "$cwd" 2>/dev/null
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

session=$(json_field "$input" session_id)
session=${session:-default}
session=$(printf '%s' "$session" | tr -cd 'A-Za-z0-9_-')
state_dir=$(state_dir) || exit 0
state_file="$state_dir/$session"

head=$(git rev-parse HEAD 2>/dev/null || echo none)
changes=$(git status --porcelain 2>/dev/null | cksum | awk '{print $1}')
now="$head:$changes"

# La primera vez en la sesión solo se guarda el punto de partida: sin cambios no hay qué anotar.
changed=1
if [ ! -f "$state_file" ]; then
  printf '%s' "$now" >"$state_file"
  changed=0
elif [ "$(cat "$state_file")" = "$now" ]; then
  changed=0
else
  printf '%s' "$now" >"$state_file"
fi

[ "$changed" = 1 ] || exit 0
workspace_load "$state_dir" "$(here)"
[ "$WS_MODE" = storage ] || exit 0

repo=$(repo_slug)
ref_hint="leave ref empty unless the knowledge comes from code already on the default branch ($(default_branch)) with no local changes, then ref=<branch>@<full sha>"
msg="Lorzu plugin: the repository changed in this session. If you learned something durable about the business or this codebase (a business rule, a decision and its reason, a domain term, a gotcha), save it with the Lorzu MCP tool kb_note (one idea per note, repo=\"${repo}\", $ref_hint). Do not note temporary state, debugging steps or the obvious. If there is nothing durable, just finish."

printf '{"decision":"block","reason":"%s"}\n' "$(json_escape "$msg")"
