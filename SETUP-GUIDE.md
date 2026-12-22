# Claude Code for ServiceNow: setup guide

This file sets up Claude Code to work with a ServiceNow instance cheaply and safely:

- Claude reads the instance through one small read-only command instead of writing background scripts and having you paste output back.
- Field names come from a cached schema, scripts are files, and logs are read directly.
- Claude never writes to the instance. You deploy every script and run every fix yourself.

## How to use this file

1. Do Part A yourself in the instance.
2. Do Part B to install the kit into your project.
3. Run the test in Part C.

Requirements: Windows with Windows PowerShell 5.1, an admin login on a **sub-production** instance, and a release that has REST API keys (the "API Key and HMAC Authentication" plugin). Do not point this at production.

---

## Part A: instance setup (you, about 15 minutes)

### A1. Create the read-only user

**User Administration > Users > New**

| Field | Value |
|---|---|
| User ID | `claude.readonly` |
| First name / Last name | `Claude` / `ReadOnly` (without a name the user shows up as a bare sys_id and cannot be found in pickers) |
| Internal Integration User | ticked |
| Company | empty |
| Domain (domain-separated instances only) | `global` or the top-level domain |

Then in the **Roles** related list add `admin` and `snc_read_only`. `admin` lets the account see system tables; `snc_read_only` blocks every insert, update and delete.

Domain note: on a domain-separated instance a user's domain is usually derived from Company. If Company is set, the Domain field snaps back and the account sees only that one domain.

### A2. Prove it cannot write

Impersonate `claude.readonly`, open any record, change a field and save. The save must be refused.

### A3. Create the API key

**System Web Services > API Access Policies > REST API Key > New**

- Name `Claude read-only`, User `claude.readonly`, Active ticked, Expiry empty. Submit.
- Reopen the record and click the lock icon next to **Token** to reveal it. Copy it exactly. It starts with `now_`. One stray character on the end makes every call fail with 401.

### A4. Create the authentication profile

**System Web Services > API Access Policies > Inbound Authentication Profile > New > Create API Key authentication profiles**

- Name `Claude API key`
- Auth Parameter: **Header for API Key** (`x-sn-apikey`, type Auth Header), not the query-parameter entry
- Leave the Authentication Policies list empty. Submit.

### A5. Create two access policies

**System Web Services > API Access Policies > REST API Access Policies > New**, twice:

| Name | REST API | Path shown |
|---|---|---|
| `Claude Table API` | Table API | `now/table` |
| `Claude Aggregate API` | Aggregate API | `now/stats` |

On both: Active ticked, Global unticked, all "Apply to all" boxes ticked, and `Claude API key` added under **Inbound authentication profiles**.

Side effect: once an API has an access policy, only the authentication methods listed in it are accepted for that API. If other integrations on the instance call the Table or Aggregate API, add their method to the same policy.

### A6. Store the instance name and key

In your own terminal. Type or paste the values yourself; do not paste the token into the Claude chat.

```powershell
setx SN_INSTANCE "your-instance-name"
```

```powershell
setx SN_APIKEY "paste-the-token-here"
```

`SN_INSTANCE` is the part before `.service-now.com`. Restart Claude Code afterwards so it sees the variables.

Several instances (DEV, UAT): name each pair instead, `SN_INSTANCE_DEV` / `SN_APIKEY_DEV`, `SN_INSTANCE_UAT` / `SN_APIKEY_UAT`, and switch per project with `/sn-target uat` (or `& .claude/tools/sn.ps1 target uat`). Named variables are read fresh on each call, so no restart is needed. Caches are kept per instance.

Why an API key and not a password: newer instances reject password-only API logins (HTTP 401 for every user, even with the correct password). The wrapper can fall back to `SN_USER` + `SN_PASSWORD`, which may work if the account has the `snc_basic_auth_api_access` role, but we did not test that.

---

## Part B: install the kit (you, about 2 minutes)

The kit's files live in this repository, not in this guide, so there is one copy to keep current.

1. Put the repository at `%USERPROFILE%\.claude\servicenow-kit` (clone it or copy the folder), and copy its `commands\*.md` into `%USERPROFILE%\.claude\commands\` so `/sn-init` and `/sn-target` work in every project.
2. Open Claude Code in your ServiceNow project and run `/sn-init --dry-run` to see what it would change, then `/sn-init`. It copies the payload into `.claude/`, merges the two hooks into `.claude/settings.json` (backing it up), adds the rules block to `CLAUDE.md` between `sn-kit` markers, and adds the cache paths to `.gitignore`.
   Without Claude: `powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\servicenow-kit\install.ps1" -Path <project> -DryRun`, then again without `-DryRun`.
3. Fill in the `<...>` values in `CLAUDE.md`: the release, scope and JavaScript mode line of the kit block, and the app, scope prefix and instances in `## ServiceNow project`. `/sn-init` reads the release and scope from the instance when the credentials from A6 are already set. Adjust the naming and update-set defaults in that section to your team's; the installer never overwrites it.
4. Restart Claude Code so the hooks, agents, skills and `/sn-task` load.

Re-running after a kit update is safe: the rules block is replaced and your release line kept; kit files you edited are reported, and `-Force` overwrites them. Claude never asks for the API token and never sets `SN_APIKEY`; you set it in A6.

---

## Part C: test

Dry run (no instance call, works before Part A is finished). It should print one `GET https://...` line:

```powershell
$env:SN_INSTANCE='example'; $env:SN_DRYRUN='1'; & .claude/tools/sn.ps1 count incident "active=true" priority
```

Live test, after Part A and a restart of Claude Code:

```powershell
& .claude/tools/sn.ps1 count incident "active=true" priority
```

You should see one `priority|count` line per priority. Then ask Claude: "How many active incidents are there per state?" The first time it runs the wrapper it asks permission; choose "always allow".

---
## Part D: daily use


### Working with the agents

Your main session plans and delegates; four agents in `.claude/agents/` do the work, each on the model that fits it:

| Agent | Model | Does |
|---|---|---|
| `sn-scout` | Haiku | Counts, field names, existing scripts, repo search. Read-only. |
| `sn-builder` | Sonnet | Writes scripts to `src/` and `fixes/`. Never deploys. |
| `sn-reviewer` | Opus | Checks scripts before you deploy; `VERDICT: PASS` or a list of issues. |
| `sn-logs` | Haiku | Wide log sweeps. A quick check after a test is done by the main session from grouped `sn logs` output. |

Ask for the outcome ("backfill the category on old incidents", "add a business rule that ..."), or start with `/sn-task <slug> <what it is>`. The session runs scout -> builder -> reviewer, keeps notes in `.claude/sn-work/<task>.md`, and tells you a script is ready only after `PASS`. You deploy, then say "check the logs".

All agents run on your Claude plan. The main session defaults to Sonnet (`"model": "sonnet"` in `.claude/settings.json`); switch to Opus in the model picker for design questions or hard debugging. Small questions (a few counts, one field) are answered directly without an agent. `sn-lint.ps1` checks every script written to `src/` or `fixes/` automatically, so the Opus reviewer only judges logic. The guard hook applies to agents too, and none of them can write to the instance.

### Reading the instance

Ask in plain words. Claude picks the cheapest command.

| You say | Claude runs |
|---|---|
| "How many open P1 incidents per assignment group?" | `sn count incident "active=true^priority=1" assignment_group` |
| "Show me 5 change requests stuck in Assess" | `sn query change_request "state=-4" number,short_description,assigned_to.name 5` |
| "What fields does sc_req_item have for delivery?" | `sn schema sc_req_item`, then a grep of the cached file |
| "Is `u_vendor` on incident a reference?" | `sn schema incident u_vendor` (prints that field, or `MISSING`) |
| "What does the IncidentUtils script include do?" | `sn src sys_script_include IncidentUtils`, then reads the relevant function |

### Writing or changing a script

> "Add a before business rule on incident: when priority changes to 1, set assignment group to Major Incident."

Claude checks the fields, looks for an existing script include, writes `src/incident/<name>.js` with the record settings in a header comment, and replies with the path and what to test. You open the file, paste it into the instance, and test.

> "Tested, the group is not being set."

Claude reads the recent syslog itself and edits the file. You paste the new version.

### Data fixes

> "Fix script: set category to 'network' on all active incidents where the CI is a router."

Claude counts the matching rows, shows three samples, writes `fixes/<date>-<slug>.js`, and tells you the expected count and whether business rules will fire. Then:

1. Run it in Scripts - Background as written (`DRY_RUN = true`). Check that `matched=` equals the count Claude gave you.
2. Change `DRY_RUN` to `false` and run it again.
3. Tell Claude "done". It re-counts to confirm.

Keep the printed sys_id list; it is your record of what was changed.

## Habits that keep token use low

- **One task per session.** Start a new session, or use `/clear`, when you move to an unrelated script.
- **Name the table and the artifact** in your request ("the before business rule on incident called Set MI Group"). It saves a search.
- **Do not paste records, logs or scripts into chat.** Tell Claude where to look; the wrapper returns a fraction of the size.
- **Do not paste update-set XML.** Save it as a file and name the record you care about.
- **Say "edit the file"** if Claude starts reprinting a whole script.
- **Do not edit `CLAUDE.md` in the middle of a session**; it resets the prompt cache. Edit it between sessions.
- **Use a smaller model for routine scripts** and switch up only for design questions.

## Wrapper reference

```
sn query  <table> <encodedQuery> <fields> [limit=20]
sn get    <table> <sys_id> <fields>
sn count  <table> [encodedQuery] [groupByField]
sn schema <table> [field,field,...] [refresh]
sn src    <table> <name|sys_id> [field,field,...=script]
sn logs   [minutes=5] [sourceContains] [rows=100]
sn target [name|none]
```

- The field list is mandatory. The row limit defaults to 20 and cannot exceed 100.
- Values are raw (sys_ids for references). Dot-walk for names: `assigned_to.name`.
- Cells are cut at 200 characters.
- `schema` includes inherited fields (for example `task` fields on `incident`) and caches to `.claude/sn-cache/schema/` (`.claude/sn-cache/<target>/schema/` with a target). Add `refresh` after you change a table. Name fields to print only those, plus a `MISSING:` line for unknown ones.
- `src` saves each named field to its own file (a widget: `script,client_script,template,css,link`).
- `logs` reads up to 100 rows and prints one line per distinct message (numbers and sys_ids masked when grouping), at most 30 lines.
- `SN_DRYRUN=1` prints the URL without calling the instance.
- `target` shows the current instance and the available ones; `target uat` switches (saved in `.claude/sn-target`), `target none` goes back to `SN_INSTANCE`.

## Troubleshooting

Every row below is something we actually hit during setup.

| Symptom | Cause and fix |
|---|---|
| HTTP 401 with the API key on every call | The stored token is not exactly the token on the record (ours had one stray `-` on the end). Reveal the token again, compare the first and last characters, and re-run `setx SN_APIKEY`. |
| `query` works but `count` returns 401 | The `Claude Aggregate API` access policy is missing. |
| HTTP 401 with a correct password, for every user including admins | The instance blocks password-only API logins. Use the API key. |
| `set SN_APIKEY, or SN_USER and SN_PASSWORD` | The variables were set after Claude Code started. Restart it. |
| Queries return 0 rows, or only one domain is visible | The API user sits in one domain. Clear Company, set Domain to global or top level, save, and confirm it did not snap back. |
| The user cannot be found when adding it to a group | It has no first and last name; pickers search the name, not the User ID. |
| Nothing appears when typing a password in a terminal | Normal. Password prompts hide input. Type it and press Enter. |
| `Blocked: call the instance through .claude/tools/sn.ps1` | The guard hook stopped a raw REST call. Intended. |
| The hook never fires | `.claude/settings.json` was not merged, or Claude Code was not restarted. |

## Limits

- Read-only by design. There is no deploy command; you paste scripts into the instance yourself.
- The wrapper and hook are Windows PowerShell and assume Windows.
- Row limit is 20 by default and 100 at most; cell values are cut at 200 characters.
