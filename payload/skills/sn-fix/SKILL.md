---
name: sn-fix
description: Write a ServiceNow background script that changes data (data fix, bulk update, cleanup, backfill). Use whenever the user asks for a fix script or bg script that updates or deletes records.
---

With the agents, step 1 is sn-scout's and the check after the real run is the orchestrator's; sn-builder does steps 2-4. In a single session without agents, do all of it yourself.

1. Verify first: `sn count` the encoded query and `sn query` 3 sample rows with the fields being changed. Tell the user the count. If it is 0 or far from what they expect, stop and say so.
2. Confirm field names: `sn schema <table> <fields>`.
3. `Copy-Item .claude/templates/sn-fix.js fixes/<yyyy-mm-dd>-<slug>.js`, then Edit only SLUG, TABLE, QUERY, LIMIT, BATCH, RUN_RULES and the `setValue` assignments. Never retype or restructure the skeleton: the reviewer diffs against it.
4. Reply with the file path, the expected count, and the RUN_RULES decision in one line. Do not print the script in chat.
5. The user runs it with `DRY_RUN = true`, checks `matched=` against the count, then flips it. On a later revision, edit the file; do not regenerate it.

What the skeleton already does (do not add it again): logs the current update set and flags a Default or closed one, validates the query, aborts when the live total exceeds LIMIT unless BATCH, writes only when `!DRY_RUN`, logs `matched=` / `would update` / `updated` and the ids with a `[SLUG]` prefix for `sn logs`.

Rules:
- State the RUN_RULES choice and its consequence (business rules, flows, notifications); never leave it implicit.
- Deletes: replace `gr.setValue(...)` + `gr.update()` with `gr.deleteRecord()` inside the same `if (!DRY_RUN)`; never `deleteMultiple()`; LIMIT at most 500 per run.
- More than 1000 rows: say so and propose batches (`BATCH = true`, and how many runs); do not raise LIMIT silently. Batching only terminates if the fix changes a queried field.
- Scoped app: `autoSysFields` and `setWorkflow` are unavailable in some scopes; say so and run the script in global.
- After the real run, verify with `count` on the same query (expect 0 if the fix changes a queried field).
