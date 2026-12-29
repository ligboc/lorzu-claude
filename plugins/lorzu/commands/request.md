---
description: Ask Lorzu for a product change (a feature, a fix or a small tweak)
argument-hint: "[what you want]"
---

What the person wants: $ARGUMENTS

1. If the `lorzu` MCP server does not offer `start_request`, tell the person in one line that this
   organization does not take requests through Lorzu here, and stop. If it asks for login, tell them
   to run `/mcp` and authenticate Lorzu.
2. If they did not say what they want, ask them. Otherwise call `start_request` with **their own
   words**: do not add requirements, decisions or technical details they did not give. If they
   brought a design (screens, mockups), pass it in `design_refs`.
3. If the result is a model call (it starts with `call_id`), answer it as `/lorzu:pending` explains,
   only the calls of this request, until something for the person arrives.
4. If the result starts with `code_needed`, now or after a `reply` or a `confirm`, Lorzu works with the
   repositories of this folder: read `${CLAUDE_PLUGIN_ROOT}/guides/folder.md` and follow it. There, PLUGIN is
   `${CLAUDE_PLUGIN_ROOT}` and DATA is `${CLAUDE_PLUGIN_DATA}`. Then go on with the request. If it
   starts with `deliver_task`, do the same with that guide.
5. Relay every question and proposal from Lorzu **verbatim**, and wait. Send the person's answer with
   `reply`, in their words. Never answer for them.
6. Call `confirm` only after the person has explicitly said yes to the proposal they read, with their
   exact words in `user_confirmation`. Claude Code will ask them once more, showing those words. If
   they reject it, do not insist: ask what they want to change.
7. When the tasks are ready to code, tell the person that `/lorzu:task` takes the next one.
