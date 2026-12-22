## ServiceNow project
- App: <FILL IN>, scope prefix `<x_prefix | global>`. Instances: <dev = build, uat = test>. Production is never touched from here.
- One update set per story, named `<STORY>_<short_desc>`; it must be current before I run anything. Out of bounds: <tables or apps not to touch, or none>.
- Names: script include `<Prefix><Area>Utils` (PascalCase); business rule `<Table> - <what it does>`; client script `<Table> - <field> - <what>`; system property `<scope>.<area>.<name>`; log prefix `[<ScriptName>]`.
- Never modify out-of-box records: extend the script include, clone the widget, add a new rule. If a task seems to need an OOB change, say so and stop.
- Configuration before code: UI policy, data policy, ACL, flow or a system property before a script. When one fits, propose it instead.
