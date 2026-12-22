---
name: sn-artifact
description: Write or change ServiceNow code artifacts - business rule, script include, client script, GlideAjax, UI policy script, UI action, ACL script, scheduled job, script action, Service Portal widget. Use for any new or modified platform script.
---

With agents, sn-scout does step 2 and sn-builder steps 1 and 3; alone, do all of it.

1. Existing artifact: `sn src <table> <name> [fields]` (widget: `script,client_script,template,css,link`), copy into `src/<table>/...` and Edit there; `.claude/sn-cache/` is scratch. New: `src/<table>/<name>.js` or `src/widgets/<slug>/`. GlideAjax pair: `Copy-Item` `.claude/templates/glideajax-include.js` and `glideajax-client.js`, then Edit.
2. `sn schema <table> <fields>`; look for an existing script include (`sn query sys_script_include "nameLIKE<term>^active=true" name,api_name`); if configuration would do it (UI policy, data policy, ACL, flow), propose that instead.
3. First line of each file is the record settings: `// sys_script | incident | before | insert,update | order 100 | condition: current.priority.changes()`. Reply with the path, those settings and what to test; never the script.

Standards: `.claude/rules/sn-server.md`, `sn-client.md`, `sn-widget.md` load when you touch a matching file under `src/`; Read the one for your file first if it is not in context yet.
