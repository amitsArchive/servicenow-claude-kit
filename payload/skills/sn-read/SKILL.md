---
name: sn-read
description: Read data, schema, script source or logs from the ServiceNow instance. Use before writing any script that depends on field names, existing records or existing code, and whenever the user asks what is in the instance.
---

Use the wrapper; never a background script, never REST directly. Chain independent calls in one PowerShell command (`$sn = '.claude/tools/sn.ps1'; & $sn count ...; & $sn schema ...`).

```
& .claude/tools/sn.ps1 count  <table> ["<query>"] [groupBy]       cheapest: stop if a number or distribution answers it
& .claude/tools/sn.ps1 schema <table> <f1,f2,...> [refresh]        those fields, then MISSING: for unknown ones
& .claude/tools/sn.ps1 query  <table> "<query>" <fields> [limit]   fewest fields, 20 rows; dot-walk (assigned_to.name)
& .claude/tools/sn.ps1 get    <table> <sys_id> <field>             one field prints whole
& .claude/tools/sn.ps1 src    <table> <name|sys_id> [f1,f2,...]    saves to .claude/sn-cache/, prints paths; Grep, then Read the range
& .claude/tools/sn.ps1 logs   [minutes=5] [source] [rows=100]      grouped by message, newest first
& .claude/tools/sn.ps1 target                                      which instance; switch only when the user asks
```

- Raise a `query` limit only when 20 rows cannot answer it. Cells are cut at 200 characters and `|` in data shows as `/`; `get` the one field when a cut value matters.
- `src` on tables without a `name` field takes a sys_id (`sys_ui_policy`: `script_true,script_false`).
- Tables: `sys_script`, `sys_script_include`, `sys_script_client`, `sys_ui_policy`, `sys_ui_action`, `sys_security_acl`, `sysevent_script_action`, `sp_widget`, `sys_properties`, `sys_choice` (`name=<table>^element=<field>`).
