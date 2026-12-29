#!/usr/bin/env bash
# Sends Lorzu a copy of one commit, to the one-time address that register_repos gives. Only what is
# committed: it is made from the commit, without reading the working folder, and it changes nothing.
# usage: send-code.sh <folder> <base_sha> <upload_url> <file-with-the-token
#
# The token comes in the standard input and goes to curl through another one: it is never in an argument,
# a file or what this prints.
{ set +x; } 2>/dev/null
set -u
# shellcheck source=common.sh
. "$(cd "$(dirname "$0")" && pwd)/common.sh"

MAX_BYTES=209715200 # what Lorzu accepts

[ $# -eq 3 ] || usage "send-code.sh <folder> <base_sha> <upload_url> <file-with-the-token"
REPO=$1 COMMIT=$2 url=$3
[ ! -t 0 ] || usage "send-code.sh <folder> <base_sha> <upload_url> <file-with-the-token"
token=""
read -r token || :
export -n token
token=${token%$'\r'}
case "$token" in ''|*[!A-Za-z0-9._~+/=-]*) stop bad_token "No token came in the standard input, or it is not one of Lorzu's. Nothing was sent." ;; esac

# Only https; this computer without it is for the tests. The address goes to curl as it is: no user, no
# spaces or quotes.
proto="=https"
case "$url" in
  *[!A-Za-z0-9._~:/%?=\&-]*) url="" ;;
  https://[A-Za-z0-9]*) ;;
  http://localhost/*|http://localhost:[0-9]*/*|http://127.0.0.1/*|http://127.0.0.1:[0-9]*/*) proto="=http" ;;
  *) url="" ;;
esac
if [ "$proto" = "=http" ]; then
  port=${url#http://}; port=${port%%/*}; port=${port#*:}
  case "$port" in localhost|127.0.0.1) ;; *[!0-9]*) url="" ;; esac
fi
[ -n "$url" ] || stop bad_address "The address is not https. Nothing was sent."

valid_sha "$COMMIT" && [ "$(commit_of "$COMMIT")" = "$COMMIT" ] || stop no_commit "That commit is not in this repository. Nothing was sent."
command -v curl >/dev/null 2>&1 || stop no_curl "curl is not installed. Nothing was sent."
work_folder && bare_view || stop no_copy "The copy could not be made. Nothing was sent."
in_view archive --format=tar.gz --prefix=repo/ "$COMMIT" >"$WORK/code.tar.gz" 2>/dev/null ||
  stop no_copy "The copy of the commit could not be made (a partial clone may miss files). Nothing was sent."
size=$(($(wc -c <"$WORK/code.tar.gz")))
[ "$size" -le "$MAX_BYTES" ] || stop too_large "The copy takes $((size / 1048576)) MB and Lorzu accepts up to $((MAX_BYTES / 1048576)). Nothing was sent."

set -- -q --config - -sS --globoff --proto "$proto" --max-redirs 0 --connect-timeout 20 --max-time 570 \
  --speed-limit 1 --speed-time 180 -H 'Content-Type: application/gzip' --upload-file "$WORK/code.tar.gz" \
  -o "$WORK/answer" -D "$WORK/headers" -w '%{http_code}'
[ "$proto" = "=https" ] || set -- "$@" --noproxy '*'
code=$(printf 'header = "Authorization: Bearer %s"\n' "$token" | curl "$@" "$url" 2>/dev/null)
case "$code" in [1-5][0-9][0-9]) ;; *) code=000 ;; esac

# reason prints what Lorzu answered, in one short line and never with the token.
reason() {
  local text
  text=$(json_field "$(head -c 20000 "$WORK/answer" 2>/dev/null)" error.message | tr -s '\000-\040\177' ' ')
  text=${text//"$token"/(token)}
  printf '%s' "${text:0:300}"
}

case "$code" in
  204) printf 'sent %s\n%s KB, only committed files\n' "$COMMIT" "$(((size + 1023) / 1024))" ;;
  401) stop expired "The address was already used or expired. Call register_repos again and use the new one." ;;
  413|422) stop refused "Lorzu did not accept the copy: $(reason) The address still works until it expires." ;;
  429)
    wait=$(tr -d '\r' <"$WORK/headers" | awk 'tolower($1) == "retry-after:" { s = $2 } END { print s }')
    case "$wait" in ''|*[!0-9]*|??????*) wait=60 ;; esac
    stop busy "Lorzu is receiving other copies. Send it again in $wait seconds; the address still works until it expires."
    ;;
  000) stop no_answer "Lorzu did not answer. Check the connection and send it again; if the address expired, call register_repos again." ;;
  *) stop failed "Lorzu answered $code: $(reason) Send it again in a minute; if it goes on, call register_repos again." ;;
esac
