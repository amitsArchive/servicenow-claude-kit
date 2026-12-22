<!-- sn-kit:begin v2 - install.ps1 replaces this block on re-run and keeps your first rule line -->
## ServiceNow
- Instance release: <FILL IN>. Scope: <global | x_scope_prefix>. JavaScript mode: <ES5 | ES2021>.
- Instance access only through `.claude/tools/sn.ps1` (read-only). Never raw REST; never read or print `SN_APIKEY` / `SN_PASSWORD`. I deploy and run every write myself.
- Several instances: `sn target` shows the current one; switch only when I ask. When more than one exists, name the instance in answers and never mix facts across instances.
- Never guess a field name: `sn schema <table> <field,...>` confirms them and lists the MISSING ones.
- Read data with `sn` (`count` before `query`), never with a background script.
- Every background script that writes starts from `.claude/templates/sn-fix.js` (skill `sn-fix`): `var DRY_RUN = true;` and the update-set line stay. No exceptions.
- Scripts are files under `src/` or `fixes/`. Reply with path + what changed, never the script; revisions are edits.
- Never read update-set or exported XML whole: grep by name or sys_id, then read the range.
- After I test, run `sn logs` yourself; do not ask me to paste logs.
- A few small `sn` reads: answer directly. Anything that writes a script or reads source, logs or more than 2 tables: follow `.claude/commands/sn-task.md` (read it first if `/sn-task` was not used).
- Effort stays at medium for this session and every agent call, except sn-scout (haiku, low effort - fetching only).
<!-- sn-kit:end -->
