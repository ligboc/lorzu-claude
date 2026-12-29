#!/usr/bin/env bash
# Funciones comunes de los hooks. Sin red: los hooks solo leen git y le piden cosas a Claude; lo
# que llega a Lorzu pasa por el MCP (con el login OAuth de la persona).

# Bytes, not characters: the same behaviour in every awk, sed and grep, and no error on odd input.
export LC_ALL=C
umask 077
PLUGIN_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# repo_slug imprime owner/name del remoto origin (GitHub), o nada.
repo_slug() {
  local url
  url=$(git remote get-url origin 2>/dev/null) || return 0
  url=${url%.git}
  case "$url" in
    git@*:*) url=${url#*:} ;;
    ssh://*|https://*|http://*) url=${url#*://}; url=${url#*@}; url=${url#*/} ;;
    *) return 0 ;;
  esac
  # The slug goes into instructions for Claude: only GitHub's characters.
  case "$url" in
    *[!A-Za-z0-9._/-]*) return 0 ;;
    */*) printf '%s' "$url" | awk -F/ '$(NF-1) != "" && $NF != "" {print $(NF-1)"/"$NF}' ;;
  esac
}

# default_branch imprime la rama por defecto según origin/HEAD (main si no se sabe).
default_branch() {
  local ref
  ref=$(git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null) || { printf 'main'; return; }
  printf '%s' "${ref#refs/remotes/origin/}"
}

# json_scan walks the JSON of stdin and prints values still escaped, one per line. With all=0, the
# value (string, number or literal) at exactly the path `want` ("tool_input.repo"); with all=1, every
# string at that path or below it. It follows the structure, so text inside a string can never pass
# for a field: a record ends at each quote, and a quote after an odd number of backslashes is part of
# the string. No jq: it may not be installed.
json_scan() {
  awk -v want="$1" -v all="$2" '
    function path(  i, p) {
      p = ""
      for (i = 1; i <= depth; i++) p = p (i > 1 ? "." : "") (type[i] == "[" ? "[]" : key[i])
      return p
    }
    function wanted(  p) { p = path(); return p == want || (all && index(p, want ".") == 1) }
    function flush() {
      if (lit != "" && !all && path() == want) { print lit; done = 1 }
      lit = ""
    }
    BEGIN { RS = "\""; depth = 0; lit = "" }
    instr {
      n = 0
      for (i = length($0); i > 0 && substr($0, i, 1) == "\\"; i--) n++
      if (iskey) name = name $0
      else if (emit) printf "%s", $0
      if (n % 2) {
        if (iskey) name = name "\""
        else if (emit) printf "\""
        next
      }
      instr = 0
      if (iskey) key[depth] = name
      else if (emit) { printf "\n"; if (!all) exit }
      next
    }
    {
      len = length($0)
      for (i = 1; i <= len; i++) {
        c = substr($0, i, 1)
        if (c == "{" || c == "[") { depth++; type[depth] = c; key[depth] = ""; expect = (c == "{") }
        else if (c == "}" || c == "]") { flush(); if (--depth < 0) exit; expect = 0 }
        else if (c == ",") { flush(); expect = (type[depth] == "{") }
        else if (c == ":") expect = 0
        else if (c != " " && c != "\t" && c != "\n" && c != "\r") lit = lit c
        if (done) exit
      }
      instr = 1; iskey = expect; name = ""; emit = (!iskey && wanted())
    }'
}

# json_unescape decodes the escapes of a JSON string read from stdin. A \uXXXX outside printable
# ASCII stays as it is: Claude Code sends other characters as plain UTF-8. With "exact" the control
# characters are decoded too, to compare a text byte by byte; it is never shown.
json_unescape() {
  awk -v exact="${1:-}" '
    function hex(s,  i, n) {
      n = 0
      for (i = 1; i <= 4; i++) n = n * 16 + index("0123456789abcdef", tolower(substr(s, i, 1))) - 1
      return n
    }
    BEGIN {
      RS = "\\"
      ascii = " !\"#$%&" sprintf("%c", 39) "()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"
    }
    NR == 1 || plain { printf "%s", $0; plain = 0; next }
    $0 == "" { printf "\\"; plain = 1; next }
    {
      c = substr($0, 1, 1); rest = substr($0, 2)
      if (c == "n") c = "\n"
      else if (c == "t") c = "\t"
      else if (c == "r") c = "\r"
      else if (c == "b" || c == "f") c = (exact ? (c == "b" ? "\b" : "\f") : " ")
      else if (c == "u") {
        n = hex(substr($0, 2, 4))
        if (n >= 32 && n <= 126) c = substr(ascii, n - 31, 1)
        else if (exact && n > 0 && n < 32) c = sprintf("%c", n)
        else c = "\\u" substr($0, 2, 4)
        rest = substr($0, 6)
      }
      printf "%s%s", c, rest
    }'
}

# json_field prints the decoded value at a path of the hook's input: json_field "$input" tool_input.repo
json_field() {
  printf '%s' "$1" 2>/dev/null | json_scan "$2" 0 | tr -d '\n' | json_unescape "${3:-}"
}

# response_text prints the text of tool_response that starts with "<key>: ". Where an MCP tool's text
# comes in is not documented (a string, a list of blocks, JSON inside a string), so every string is
# looked at, but only one whose very beginning is that key counts.
response_text() {
  _strings_with "$1" tool_response "$2" 1
}

_strings_with() { # json, path, key, levels of JSON inside a string to open
  printf '%s' "$1" 2>/dev/null | json_scan "$2" 1 | while IFS= read -r raw; do
    text=$(printf '%s' "$raw" | json_unescape)
    case "$text" in
      "$3: "*) printf '%s' "$text"; break ;;
      '['*|'{'*)
        [ "$4" -gt 0 ] || continue
        text=$(_strings_with "{\"in\":$text}" in "$3" 0)
        [ -z "$text" ] || { printf '%s' "$text"; break; } ;;
    esac
  done
}

# line_value prints the value of the first "<key>: value" line of a text.
line_value() {
  printf '%s\n' "$1" | sed -n "s/^$2: //p" | head -n1
}

# json_escape escapa un texto para meterlo en un string JSON.
json_escape() {
  printf '%s' "$1" | tr -d '\000-\010\013\014\016-\037\177' | awk 'BEGIN { ORS = "" } {
    gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t"); gsub(/\r/, "")
    if (NR > 1) print "\\n"
    print
  }'
}

# state_dir imprime el directorio de estado del plugin (datos del plugin, o TMPDIR) y lo crea.
state_dir() {
  local d="${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/lorzu-claude}"
  mkdir -p "$d" 2>/dev/null && printf '%s' "$d"
}

now() { printf '%s' "${LORZU_NOW:-$(date +%s)}"; } # LORZU_NOW (epoch) exists for the tests

hash_key() { printf '%s' "$1" | cksum | awk '{print $1}'; }

# digest prints the same hash for the same text, whatever the folder (a repository can use another format).
digest() {
  printf '%s' "$1" | (cd / && unset GIT_DIR && git hash-object --stdin 2>/dev/null) || hash_key "$1"
}

lower() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }

# valid_repo: owner/name with GitHub's characters.
valid_repo() {
  case "$1" in
    ''|*[!A-Za-z0-9._/-]*|*/*/*|/*|*/) return 1 ;;
    */*) return 0 ;;
  esac
  return 1
}

# fresh: the epoch $1 is a number, not in the future and less than $2 seconds old.
fresh() {
  case "$1" in ''|*[!0-9]*|????????????*) return 1 ;; esac
  local age=$(($(now) - 10#$1))
  [ "$age" -ge 0 ] && [ "$age" -lt "$2" ]
}

# --- State: one small file per purpose. Only modes, yes/no, times and digests. ---

# here identifies the current folder: the repository, or the folder itself outside GitHub.
here() {
  local r
  r=$(repo_slug)
  [ -n "$r" ] || r=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
  printf '%s' "$r"
}

WORKSPACE_TTL=86400
TASK_TTL=7200 # how long a claimed task lasts in Lorzu

workspace_file() { printf '%s/ws-%s' "$1" "$(hash_key "$(lower "$2")")"; }

# workspace_save dir, repo or folder, mode, repo_enabled, code_source. The source is only written when it
# is the folder: for the other organizations the file is the same as always.
workspace_save() {
  local source=""
  [ "${5:-}" != folder ] || source=" folder"
  printf '%s %s %s%s\n' "$3" "$4" "$(now)" "$source" >"$(workspace_file "$1" "$2")" 2>/dev/null
}

# workspace_load sets WS_MODE, WS_ENABLED and WS_SOURCE ("", unknown and linked if missing, expired or
# broken). A file without a source is of a linked organization, or of an earlier version.
workspace_load() {
  local mode="" enabled="" at="" source="" rest=""
  WS_MODE="" WS_ENABLED=unknown WS_SOURCE=linked
  { read -r mode enabled at source rest <"$(workspace_file "$1" "$2")"; } 2>/dev/null
  case "$source" in ''|folder) ;; *) return 0 ;; esac
  valid_mode "$mode" && [ -z "$rest" ] && fresh "$at" "$WORKSPACE_TTL" || return 0
  case "$enabled" in yes|no|unknown) ;; *) return 0 ;; esac
  WS_MODE=$mode WS_ENABLED=$enabled WS_SOURCE=${source:-linked}
}

valid_mode() { case "$1" in full|client_model|storage) return 0 ;; esac; return 1; }

# session_file dir, purpose, session, repo: the state of a session, for a repository if given.
session_file() {
  printf '%s/%s-%s' "$1" "$2" "$(hash_key "$3")"
  [ -z "${4:-}" ] || printf -- '-%s' "$(hash_key "$(lower "$4")")"
}

# --- What was delivered: open-pr.sh publishes only the change that Lorzu received. One file per task, in
# one line: the base commit, a digest of the repository and branch and, once delivered, one of the patch. ---

delivery_file() { printf '%s/delivery-%s' "$1" "$(hash_key "$2")"; }

target_digest() { digest "$(lower "$1") $2"; } # repo, branch

# delivery_load sets DL_BASE, DL_TARGET and DL_PATCH ("" if missing or broken).
delivery_load() {
  local base="" target="" patch="" rest=""
  DL_BASE="" DL_TARGET="" DL_PATCH=""
  { read -r base target patch rest <"$(delivery_file "$1" "$2")"; } 2>/dev/null
  valid_sha "$base" && [ -n "$target" ] && [ -z "$rest" ] || return 0
  DL_BASE=$base DL_TARGET=$target DL_PATCH=$patch
}

# valid_sha: the full id of a commit.
valid_sha() {
  case "$1" in ''|*[!0-9a-f]*) return 1 ;; esac
  [ "${#1}" -eq 40 ] || [ "${#1}" -eq 64 ]
}

# --- Tools and output ---

# lorzu_tool prints the name of the Lorzu tool of the input, without its server's prefix: the
# connection may have been added by hand or by this plugin. Nothing for any other server's tool.
lorzu_tool() {
  local t
  t=$(json_field "$1" tool_name)
  case "$t" in
    mcp__lorzu__*) printf '%s' "${t#mcp__lorzu__}" ;;
    mcp__plugin_lorzu_lorzu__*) printf '%s' "${t#mcp__plugin_lorzu_lorzu__}" ;;
  esac
}

# in_subagent: agent_id only comes inside a subagent.
in_subagent() { [ -n "$(json_field "$1" agent_id)" ]; }

# decide ask|deny, reason. Never "allow": it would skip the person's own permission rules.
decide() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"%s","permissionDecisionReason":"%s"}}\n' "$1" "$(json_escape "$2")"
}

# context event, text
context() {
  printf '{"hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}\n' "$1" "$(json_escape "$2")"
}

# edited_repo prints the owner/name of the repository of the file an edit tool changes. It goes by
# the file's folder (the closest one that exists), not by cwd: it may be in another repository.
edited_repo() {
  local file dir
  file=$(json_field "$1" tool_input.file_path)
  [ -n "$file" ] || file=$(json_field "$1" tool_input.notebook_path)
  [ -n "$file" ] || return 0
  case "$file" in /*) ;; *) file="$(json_field "$1" cwd)/$file" ;; esac
  dir=${file%/*}
  while [ -n "$dir" ] && [ ! -d "$dir" ]; do
    case "$dir" in */*) dir=${dir%/*} ;; *) return 0 ;; esac
  done
  (cd "${dir:-/}" 2>/dev/null && repo_slug)
}

# --- Instructions for Claude ---

# mode_msg mode, repo ("" outside a repository), repo_enabled, code_source
mode_msg() {
  local call="get_context with no repo"
  if [ "$1" = storage ]; then
    [ -z "$2" ] || call="get_context with repo=\"$2\""
    printf '%s' "Lorzu mode: storage (this replaces any earlier Lorzu mode instructions). This organization keeps its coding rules and business knowledge in Lorzu. Before working here, call the Lorzu MCP tool $call and follow the coding rules it returns. Use kb_search / kb_read before deciding anything that touches business behavior. For architecture review, curation or documentation, use the lorzu-arquitecto, lorzu-curador and lorzu-documentador subagents."
    return
  fi
  printf '%s' "Lorzu mode: $1 (this replaces any earlier Lorzu mode instructions). "
  case "$3" in
    yes) printf '%s' "The repository $2 is enabled in Lorzu: product changes go through start_request (/lorzu:request), not directly. This includes small adjustments (copy, spacing, color, a small obvious bug), because Lorzu has a short path for them. Only change code yourself to code a task claimed from Lorzu (/lorzu:task) or when the person explicitly asks you to bypass Lorzu. " ;;
    no) printf '%s' "The repository $2 is not enabled in Lorzu for this person: work in it as usual. " ;;
    *) printf '%s' "In a repository enabled in Lorzu, product changes go through start_request (/lorzu:request), not directly. " ;;
  esac
  printf '%s' "Relay Lorzu's questions and proposals to the person verbatim. Only the person answers and confirms, never a subagent."
  if [ "${4:-}" = folder ]; then
    printf '%s' " Lorzu has no linked GitHub here and works with the repositories of this folder: when a result starts with code_needed or deliver_task, do not run the commands it brings; read $PLUGIN_ROOT/guides/folder.md and follow it (there, PLUGIN is $PLUGIN_ROOT${CLAUDE_PLUGIN_DATA:+ and DATA is $CLAUDE_PLUGIN_DATA})."
  fi
  if [ "$1" = client_model ]; then
    printf '%s' " In this organization this Claude Code is the model for Lorzu's roles: when a Lorzu tool returns a model call, answer it as /lorzu:pending explains. Lorzu's background work (also when a result asks to serve it before finishing) is served only if the person agrees: tell them in one line and suggest /lorzu:pending."
  fi
}

# pending_due decide si toca pedir el trabajo pendiente de Lorzu (modo client_model): como mucho una
# vez cada LORZU_PENDING_INTERVAL segundos (30 min por defecto) por repo/carpeta. Si toca, anota la
# hora y devuelve 0; si no, 1. Sin red.
pending_due() {
  local interval=${LORZU_PENDING_INTERVAL:-1800} now last key dir file
  now=$(now)
  key=$(hash_key "$(here)")
  dir=$(state_dir) || return 1
  file="$dir/pending-$key"
  last=$(cat "$file" 2>/dev/null || echo 0)
  case "$last" in ''|*[!0-9]*) last=0 ;; esac
  [ $((now - last)) -ge "$interval" ] || return 1
  printf '%s' "$now" >"$file" 2>/dev/null || return 1
}

# pending_msg: Lorzu's background work is only announced; the person decides whether to serve it.
pending_msg() {
  printf '%s' "If the lorzu MCP server offers the tool pending_work, call it. If work is pending, tell the person in one line how many items wait and that /lorzu:pending serves them. Do not serve them unless the person agrees."
}
