---
description: Start a ServiceNow task - notes file, then scout -> plan -> builder -> you deploy and check logs
argument-hint: <slug> <what the task is>
---

Task: $ARGUMENTS

Set up before any agent call:

1. Run `.claude/tools/sn.ps1 target`. Copy `.claude/templates/sn-task.md` to `.claude/sn-work/<slug>.md` and fill the header: title, that instance, the goal in one sentence, `Status: scouting`.
2. Check `PROJECT-INDEX.md` for tables/fields/scripts already confirmed. Put any that match straight into `## Facts` yourself; send sn-scout only what's missing or looks stale.
3. Put the notes path in every agent brief. Only you write to it: paste each returned block under its section (sn-scout `## Facts`, sn-plan `## Plan`, sn-builder `## Files`) and keep `Status:` current.

Flow:

- **Yourself, no agent:** a few `count`/`query`/`get` calls, one `schema` lookup, or any `sn logs` read, however wide.
- **sn-scout** for counts, fields and existing code. Independent questions go out as parallel calls.
- **sn-plan** once the facts are in the notes, before any file is written. One plan per change set.
- **sn-builder** once the plan is in the notes. One at a time per set of files. Lint runs and must be clean before I deploy - check sn-builder's reply yourself before deploying.
- I deploy and run it, then run `sn logs <minutes> [source]` myself: its output is grouped and small. Errors -> the log lines and file paths to sn-builder, then I redeploy.
- Once logs confirm it worked, set `Status: done`, then append one line to `CHANGELOG.md` (date | slug | table(s) | script/record path | one-line what/why) and merge any new facts from `## Facts`/`## Files` into `PROJECT-INDEX.md` (tables & fields, script inventory, update set). Both files are append-only: add lines, don't rewrite existing ones.

Briefs: the notes path, the one question or job, and what to return (counts, `path:line`). Never ask for transcripts, full command output or a before/after of every line. Effort follows CLAUDE.md; sn-plan and sn-builder are pinned to `claude-sonnet-5-5`.
