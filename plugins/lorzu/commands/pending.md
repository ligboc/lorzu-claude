---
description: Serve Lorzu's pending model calls and background work (organizations in client_model mode)
---

In organizations whose key policy is `client_model`, Lorzu has no model of its own: you are its
model. Serve Lorzu now, as a loop. Only do this if the `lorzu` MCP server offers `next_model_call`
and `submit_model_result`; if it does not, tell the person in one line that this organization does
not use client_model mode, and stop.

The person decides when to serve background work: running this command is their yes. If you got here
because a result or a notice said that work is pending, tell them in one line and ask first.

## With subagents

Every call says its `recommended_level`, and so does a claimed task. If you can launch subagents,
this conversation only coordinates, and each step runs on the model for its level:

| `recommended_level` | Model |
|---|---|
| `high` | `opus` |
| `medium` | `sonnet` |
| `light` | `haiku` |

- **Each call.** Launch the `lorzu-modelo` subagent on that model and give it only the `call_id`: it
  fetches the call with `full: true`, reads every part, answers it and goes on while the calls are of
  the same `thread_id`. Do not answer that call here too.
- **A call of another thread.** The subagent does not answer it: it returns its `call_id`,
  `session_id`, `role`, `recommended_level` and `thread_id`. Launch the next subagent with them. If
  that thread already has a subagent you can resume, resume it; otherwise use a new one.
- **`reviewer` and `design_reviewer` calls.** Always a **new subagent** for that thread: never the one that
  wrote the code, nor one that reviewed an earlier delivery, nor the same one for both. Each review has to
  be made with fresh eyes.
- **Coding a task.** Call `claim_next_task` here and give the whole result to a `lorzu-programador`
  subagent on the model for its level. If the review asks for changes, give the correction, with the
  review's comments, to `lorzu-programador` on the level that result recommends. That agent delivers
  and returns here anything else, without answering it.
- **What is for the person** (a message, a question, a proposal to confirm) always comes back here.
  Relay it **verbatim**. A subagent never answers for the person and never calls `reply` or `confirm`.

- **`code_needed` and `deliver_task`** (organizations that work with the folder, without a linked GitHub)
  are done here, never by a subagent: read `${CLAUDE_PLUGIN_ROOT}/guides/folder.md` and follow it. There,
  PLUGIN is `${CLAUDE_PLUGIN_ROOT}` and DATA is `${CLAUDE_PLUGIN_DATA}`. Then go on with the loop.

It is only a recommendation, so never stop because of it. If that model is not available, launch the
subagent without choosing one. If you cannot launch subagents, or the call has no
`recommended_level`, answer it yourself with the loop below. Speak of the recommended level only: do
not claim which model answered.

The first request of a team takes longer: before its first question, Lorzu reads the team's repositories,
with calls of the `documenter` role. Tell the person in one line, and go on with the loop.

## The loop

This is how each call is answered, by you or by the subagent:

1. Call `next_model_call` (with no arguments the first time).
2. If it says nothing is pending, stop and tell the person in one line what you served (or that
   nothing was waiting). If it says work is still starting and asks you to call again, call it
   again (a few times at most).
3. If it returns a model call, you are acting as the model for the role it states. Produce the next
   assistant message exactly as that model would: text and/or tool calls (`tool_use`) chosen **only
   from the tools the call lists**, with `input` valid for each tool's schema. Never run those
   tools yourself, never address the person, never answer on the person's behalf. Send it with
   `submit_model_result(call_id, content)` where `content` is a list of blocks
   (`{"type":"text","text":...}` / `{"type":"tool_use","name":...,"input":{...}}`). Do not use any
   other tool of this conversation to do the call's work.
4. Parts. If the call arrives split into parts, fetch the rest with `next_model_call(call_id, part)`
   until the last part, and answer only after you have read them all.
5. Threads. A later call of the same thread sends only what was added since the previous call: you
   already hold the rest in this conversation. If you no longer have the thread (new conversation,
   compaction, you lost track), call `next_model_call` or `submit_model_result` with `full: true`
   to get the whole request again before answering.
6. If `submit_model_result` rejects your answer, read the reason, fix the answer and submit it
   again for the same `call_id`.
7. A result that starts with `code_needed` or `deliver_task` is not a model call. The main conversation
   follows the guide for it, as said above; a subagent returns it as it is.
8. `submit_model_result` returns either the next model call (go back to step 3) or something else:
   - A message for the person from Lorzu: relay it **verbatim** to the person and stop the loop.
   - "Nothing pending": go back to step 1 only if you have not just seen it; otherwise stop.

Keep your own commentary to a minimum while looping; do not narrate each call. When you stop, give
the person one or two lines: how many calls you answered and, if Lorzu sent a message for them,
that message.
