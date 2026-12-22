---
paths:
  - "src/sys_script_client/**"
  - "src/catalog_script_client/**"
  - "src/sys_ui_policy/**"
  - "src/sys_ui_script/**"
  - "src/**/client.js"
---
# ServiceNow client-side rules

- Never `GlideRecord`, synchronous `getReference` or `getXMLWait` on the client. Value known at load: `g_scratchpad` from a display rule. Otherwise GlideAjax with `getXMLAnswer` and a callback.
- Only `g_form` / `g_user` / `g_scratchpad` APIs: no `document`, `window`, `$` or jQuery. DOM access breaks on upgrade and in Workspace and Service Portal.
- onChange returns early on `isLoading || newValue === ''`. onSubmit cannot wait for async calls: validate server-side in a before rule.
- Prefer a UI policy (or a data policy) for mandatory, visible and read-only. A UI policy script goes in `script_true` / `script_false` with Run scripts ticked.
- Catalog client scripts read variables by name with `g_form.getValue('<variable>')`; state where it applies (catalog item, requested item, catalog task).
- Messages: `g_form.addErrorMessage` / `showFieldMsg`, not `alert`.
