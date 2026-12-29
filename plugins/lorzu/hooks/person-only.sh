#!/usr/bin/env bash
# PreToolUse on reply and confirm: only the person answers Lorzu. A subagent can call neither, and
# confirm always asks the person, showing the words that will be recorded as their yes.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$DIR/lib.sh"

input=$(cat || true)
tool=$(lorzu_tool "$input")
case "$tool" in reply|confirm) ;; *) exit 0 ;; esac

if in_subagent "$input"; then
  decide deny "Lorzu: a subagent cannot call $tool, because only the person answers Lorzu. Stop and return Lorzu's message, verbatim, to the main conversation."
  exit 0
fi
[ "$tool" = confirm ] || exit 0

# One line, without double quotes and without control, invisible or direction-changing characters: the
# words cannot leave their quotes and dress up as another part of the dialog.
words=$(json_field "$input" tool_input.user_confirmation | tr -s '\000-\040\177' ' ' | tr '"' "'" |
  awk '{ gsub(/\342\200[\213-\217\250-\257]|\342\201[\240-\257]|\357\273\277|\330\234/, " "); printf "%s", $0 }')
max=500
if [ "${#words}" -gt "$max" ]; then
  # Bytes: drop the character the cut may have split.
  words=$(printf '%s' "${words:0:$max}" | awk '{ sub(/[\300-\377]?[\200-\277]*$/, ""); printf "%s", $0 }')
  words="$words [...] (shortened)"
fi
what="the proposal"
[ "$(json_field "$input" tool_input.kind)" != design ] || what="the technical proposal"
if [ -z "${words// /}" ]; then
  decide ask "Lorzu: confirm $what? No words of yours came with this confirmation. Accept only if you said yes."
else
  decide ask "Lorzu: confirm $what? This will be recorded as your yes: \"$words\". Accept only if you said it."
fi
