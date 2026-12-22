---
paths:
  - "src/sys_script/**"
  - "src/sys_script_include/**"
  - "src/sys_ui_action/**"
  - "src/sysauto_script/**"
  - "src/sys_security_acl/**"
  - "src/sysevent_script_action/**"
  - "src/sys_ws_operation/**"
  - "src/**/server.js"
---
# ServiceNow server-side rules
- Business rules: before sets fields on `current`; after touches related records only; async for slow or outbound work; display fills `g_scratchpad`. Never `current.update()` in a rule. Condition in the Condition field, not an `if`. No `gs.sleep`, no synchronous REST in before/after.
- Logic lives in a script include (`Class.create()`, `type`); the rule calls it in one line.
- `GlideRecordSecure` when acting for the user. `GlideAggregate` for counts, `setLimit(1)` for existence, `get()` for one record.
- `getValue` / `setValue`, never `gr.field`, in comparisons and array pushes. No dot-walk or `getRefRecord()` inside a loop: one query with `IN`.
- No hard-coded sys_ids or URLs: `gs.getProperty('<scope>.<area>.<name>', default)`. Log with `gs.info/warn/error('[ScriptName] ...')`, never `gs.log`, no debug logging left in.
- Global scope is ES5 unless CLAUDE.md says otherwise.
- UI action with client code: client `onClick` then `gsftSubmit(null, g_form.getFormElement(), '<action_name>')`; server part inside `if (typeof window == 'undefined')`.
- Scheduled job: bounded batches (`setLimit`), never unbounded. ACL script: one cheap check setting `answer`, after roles and conditions. GlideAjax include: client callable, extends `AbstractAjaxProcessor`, checks access itself.
