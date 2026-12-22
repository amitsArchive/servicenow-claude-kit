---
paths:
  - "src/widgets/**"
---
# Service Portal widget rules

- One file per `sp_widget` field: `script` -> `server.js`, `client_script` -> `client.js`, `template` -> `template.html`, `css` -> `style.scss`, `link` -> `link.js` (only when non-empty).
- Server reads and builds `data` (use `$sp` helpers and `input` on updates); the template renders `data`; the client calls `c.server.get` / `c.server.update`, never GlideRecord or raw `$http` to the Table API.
- Never edit an OOB widget: clone it, and say which widget it replaces on which page.
- Configurable values go in the option schema (`options.<name>`), not hard-coded.
- No `$rootScope` events across widgets unless the task needs it; use `spUtil` for messages and record watchers.
