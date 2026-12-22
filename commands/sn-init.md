---
description: Install the ServiceNow read-only kit (sn wrapper, guard hook, skills, rules) into this project
argument-hint: [--force] [--dry-run]
allowed-tools: PowerShell, Bash, Read, Edit, AskUserQuestion
---

Install the ServiceNow kit into the project in the current working directory. Arguments: $ARGUMENTS

## 0. Check this is a ServiceNow project first

Before running anything, look for signs: ServiceNow mentioned in `CLAUDE.md` or `README`, update-set
or exported XML, scripts using `GlideRecord` / `gs.`, a `src/` or `fixes/` folder of platform scripts,
or an existing `.claude/tools/sn.ps1`. If it is clearly not a ServiceNow project, say so and stop:
change nothing. If unclear (for example an empty folder), ask with AskUserQuestion.

## 1. Run the installer

Use the PowerShell tool. Map `--force` to `-Force` (overwrite kit files changed locally) and
`--dry-run` to `-DryRun` (report only, write nothing). With no arguments, pass none.

```
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/servicenow-kit/install.ps1"
```

It is idempotent and merges rather than overwrites: it keeps any existing `.claude/settings.json`
(backing it up first), and keeps the kit's rules in `CLAUDE.md` between `sn-kit` markers, replacing
that block on a re-run while keeping the filled-in release line. Relay its output as-is; do not
re-copy the files yourself. If it reports kit files that differ, or older ServiceNow rules in
`CLAUDE.md`, the kit was updated since this project got it: offer `--force`.

## 2. Fill in the placeholders

If the installer says `CLAUDE.md` still has `<...>` values, fill them: the release line of the
ServiceNow block, and the app name and scope prefix in `## ServiceNow project` (the same `sys_app`
row). Leave the naming and update-set defaults in that section as they are unless the user gives
their own; ask about "out of bounds" only if the user mentions tables or apps to avoid.

- If the installer did not list `SN_INSTANCE` or credentials under "still to do", read the values
  from the instance instead of asking. Never read or echo the credential variables yourself.
  In one PowerShell command: `$sn = '.claude/tools/sn.ps1'; & $sn query sys_properties "name=glide.buildname" value 1; & $sn query sys_app "scopeSTARTSWITHx_" name,scope,js_level 10`
  for the release, the scope and the JavaScript mode. Say which app you picked and why, so the user can correct it. If a call fails or
  returns no row, ask for that value instead.
- Otherwise ask the user with AskUserQuestion: release, scope (global or `x_...`), JavaScript mode
  (ES5 or ES2021).

## 3. Finish

- Repeat any "still to do" lines from the installer. Never set `SN_APIKEY` or any password yourself:
  the user runs `setx` in their own terminal.
- Tell the user to restart Claude Code so the guard hook, the lint hook, the three skills, the
  three agents (`sn-scout`, `sn-plan`, `sn-builder`) and the `/sn-task` command load.
- Say how the orchestration runs: `/sn-task <slug> <what the task is>` opens
  `.claude/sn-work/<slug>.md` from `.claude/templates/sn-task.md` and drives
  scout -> plan -> builder -> you deploy and check logs.

Windows only: the wrapper and hook are PowerShell.
