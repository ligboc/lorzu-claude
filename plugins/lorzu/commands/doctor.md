---
description: Check that Lorzu is well installed here (changes nothing)
---

Check the installation and show the person one table, in their language: check, result (ok, problem or
not checked) and what to do. **Change nothing**: do not fix, install, log in, push or write files. If a
check fails, go on with the others.

1. **Login.** Call `get_workspace` of the `lorzu` MCP server with `repo` set to this repository
   (owner/name from `git remote get-url origin`; leave it out if there is none). If it asks for login,
   the person has to run `/mcp` and authenticate Lorzu. If the server has other tools but not this one,
   it is an older Lorzu: say so and mark mode and repository as not checked.
2. **Mode.** The `mode` it returns: `full`, `client_model` (this Claude Code is Lorzu's model) or
   `storage` (Lorzu keeps the knowledge base).
3. **Repository.** `repo_enabled`. If it is `no`, someone who manages the team has to enable it in
   Lorzu's web.
4. **Git access.** Run `git push --dry-run --no-verify origin HEAD:refs/heads/lorzu-doctor-check`: it only tries, it
   does not create the branch. If it fails, deliveries can still go as a patch.
5. **Without a linked GitHub.** Only if `get_workspace` says `code_source: folder`: Lorzu works with the
   repositories of this folder. Instead of check 4, look at these:
   - `git --version` and `curl --version`: both are needed to send Lorzu the code.
   - `'${CLAUDE_PLUGIN_ROOT}/scripts/list-repos.sh'`: the repositories a request can use from here. If it
     prints `none`, the person has to open Claude Code in the project's folder.
   - `gh auth status --hostname github.com` (never with `--show-token`). gh is only needed to open the pull
     requests: without it, or without a login, each change stays ready on its branch, on this computer. To
     log in: `gh auth login`, which the person runs.
6. **Version.** Compare `version` in `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json` with
   `plugin_latest`. If it is older: `/plugin marketplace update lorzu`, then update it in `/plugin`.
7. **Duplicate connection.** Run `claude mcp list`. If Lorzu's address appears both as the plugin's
   server and as one added by hand, both work the same, but one is enough: the person can remove
   theirs with `claude mcp remove lorzu`. One added by hand has to be called exactly `lorzu`: with any
   other name the plugin's dialogs and checks do not run, so report it as a problem. If the command is not available, mark it as not checked.

Close with one line: everything is fine, or the first thing to solve.
