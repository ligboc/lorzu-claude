---
description: Take the next coding task of a confirmed Lorzu request, code it and deliver it
argument-hint: "[session_id]"
---

Request: $ARGUMENTS

1. If the `lorzu` MCP server does not offer `claim_next_task`, tell the person in one line that this
   organization does not code tasks from Lorzu here, and stop.
2. Without a `session_id`, call `get_status` and pick the request with a task ready. If there are
   several, ask the person which one. If there is none, say so and stop.
3. Call `claim_next_task` here. If it returns a model call, answer it as `/lorzu:pending` explains and
   claim again. A claimed task has a time limit: it comes in the result. If the result starts with
   `code_needed` or `deliver_task`, read `${CLAUDE_PLUGIN_ROOT}/guides/folder.md` and follow it. There,
   PLUGIN is `${CLAUDE_PLUGIN_ROOT}` and DATA is `${CLAUDE_PLUGIN_DATA}`. After sending the code, claim again.
4. If this folder is not the task's `repo`, look for it by name with
   `'${CLAUDE_PLUGIN_ROOT}/scripts/list-repos.sh'`, which also lists the repositories inside a folder. If it
   is there, tell the subagent its path. If it is not, tell the person which repository to open, or ask them
   where it is, before anyone codes.
5. Give the **whole result** to a new `lorzu-programador` subagent, on the model for its
   `recommended_level` (the table in `/lorzu:pending`). If you cannot launch subagents, code it here
   with the same limits as that agent.
6. Look at what comes back:
   - A model call of another thread, such as Lorzu's reviews (`reviewer` and `design_reviewer`): launch a
     **new** `lorzu-modelo` subagent for each one. Never the one that wrote the code.
   - Changes the review asks for: give them, with the task, to `lorzu-programador` on the level that
     result recommends, and deliver again.
   - A delivery sent back for being too large: the same subagent splits it, on the level that result
     recommends. What is left becomes the next phase; do not code it now.
   - A delivery stopped because it seems to add a secret: tell the person which files, never the
     value. Submit the same change again from here only if they say it is a false alarm. If it was
     real and is already out of the branch's commits, push the branch and submit it from here (or submit
     the patch, if the task only accepts `patch`: then nothing is pushed).
   - `deliver_task` or `code_needed`: only you act on them, with the guide of step 3. For `deliver_task` you
     publish the reviewed change with the person's access and report it.
   - A message or question for the person: relay it **verbatim**.
7. Tell the person how it ended: the pull request, or the folder and branch where the change
   stayed and what to ask for, what the tests said and what could not be checked.
   Do not merge anything, and do not take another task unless they ask.
