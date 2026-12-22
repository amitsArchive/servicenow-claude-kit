# servicenow-claude-kit

A multi-agent setup for doing ServiceNow work in Claude Code, built to keep token use low and to make a bad deploy hard. Everything here runs on a normal Claude subscription - subagents, hooks, skills and slash commands are config files, not paid features.

Instance access is **read-only**. The kit never writes to ServiceNow; you deploy and run everything yourself.

## The system

One orchestrator session plans and delegates. It never reads bulk output itself - that is the point. A `schema` dump is eaten by a cheap agent in its own context window and comes back as a few lines, so the orchestrator's transcript, which is re-sent on every turn, stays small.

| agent | model | job |
|---|---|---|
| `sn-scout` | haiku | counts, field names, existing code. Read-only, parallel-safe |
| `sn-plan` | sonnet | turns the confirmed facts into a short build plan - record type, file(s), approach, edge cases. Never writes files |
| `sn-builder` | sonnet | turns the plan into script files under `src/` or `fixes/`. Never deploys |

**Flow:** `/sn-task <slug>` -> scout -> plan -> builder -> *you deploy and check `sn logs` yourself*.

Shared state is a file, not a transcript: `.claude/sn-work/<slug>.md`, from `templates/sn-task.md`. Agents read it; only the orchestrator writes to it, pasting each returned block under `## Facts`, `## Plan`, `## Files`, `## Run`. That is what stops the next agent re-researching what the last one already confirmed.

## What keeps the cost down

- **Context isolation.** Bulk output dies in the subagent that fetched it.
- **Model tiering.** Scout is most of the calls and runs on Haiku, low effort. Plan and builder run on Sonnet, medium effort.
- **Deterministic checks cost nothing.** `tools/sn-lint.ps1` runs as a PostToolUse hook on every write to `src/` or `fixes/` and catches ES5 syntax, a missing `DRY_RUN`, `deleteMultiple`, `current.update` in a before rule, client-side `GlideRecord`, hard-coded sys_ids. Its result is the last check before you deploy - there is no separate reviewer agent.
- **Skills load on demand** - `sn-read`, `sn-fix`, `sn-artifact` enter context only for the agent that needs them.

## Safety

- `hooks/sn-guard.ps1` (PreToolUse) blocks direct REST calls and HTTP clients aimed at the instance, reads of the API key, and environment dumps - including inside a script that a command would run. It fails closed.
- The real boundary is the instance side: an API user with `snc_read_only`. The hook is a speed bump, not the security model.
- Every background script that writes ships with `var DRY_RUN = true;` and names the current update set through `gs.info` before it touches anything.

## Install

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Path C:\path\to\your\project -DryRun
```

Drop `-DryRun` to write. It is idempotent: it copies the payload into `.claude/`, merges its two hooks into an existing `settings.json` without disturbing your own keys, keeps the kit's rules in `CLAUDE.md` between `sn-kit` markers (replacing that block on a re-run while keeping your filled-in release line), and adds the cache paths to `.gitignore`. Re-run with `-Force` to overwrite kit files you have edited locally - it does not delete a file an older kit installed that this one no longer ships, so remove those by hand after a `-Force` upgrade.

Then fill in the release, scope and JavaScript mode on the first line of the ServiceNow section of your `CLAUDE.md`, and the app name / scope prefix in the `## ServiceNow project` section, and set the credentials with `setx`: the instance name, then the API key. Use suffixed names for several instances, switched with `/sn-target`. Restart Claude Code afterwards.

`SETUP-GUIDE.md` has the instance-side half: the read-only user, the API key, the access policies, and a test that proves the account cannot write.

## Layout

```
install.ps1           idempotent installer
SETUP-GUIDE.md        instance setup + every file reproduced in full
commands/             /sn-init, /sn-target  (user-level commands)
payload/              everything that lands in .claude/
  agents/             the three subagents - scout, plan, builder
  commands/sn-task.md /sn-task - starts a task and states the flow
  templates/          the task-notes skeleton
  skills/             sn-read, sn-fix, sn-artifact
  tools/              sn.ps1 (read-only wrapper), sn-lint.ps1
  hooks/              sn-guard.ps1
  settings.json       hook wiring, default model
  CLAUDE.servicenow.md  the rules block appended to your CLAUDE.md
```
