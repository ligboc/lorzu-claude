---
description: See how your Lorzu requests are going and which ones wait for you
argument-hint: "[session_id]"
---

If the `lorzu` MCP server does not offer `get_status`, tell the person in one line that this
organization has no requests in Lorzu here, and stop.

Call `get_status` (with `session_id` if the person gave one: $ARGUMENTS) and summarize it in their
language, short:

1. **First what waits for them**: a question to answer, a proposal to confirm, a paused request or a
   task ready to code. Say what each one needs. If Lorzu's question or proposal comes in the result,
   relay it verbatim.
   A request in phases may wait for the yes to its next phase, or for someone to merge the last one: say
   which, and in which phase it is.
2. Then the rest, one line per request: title, status and links to its pull requests.

If the result starts with `code_needed` (Lorzu waits for the code of this folder) or `deliver_task` (a
reviewed change to publish), read `${CLAUDE_PLUGIN_ROOT}/guides/folder.md` and follow it. There, PLUGIN is
`${CLAUDE_PLUGIN_ROOT}` and DATA is `${CLAUDE_PLUGIN_DATA}`.

If the list only says that a request waits for one of those two, call `get_status` with its `session_id` to
see it whole.

For the rest, only show it. Do not answer, confirm, resume or cancel anything unless the person asks.
