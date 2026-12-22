# <task title>

Instance: <dev|uat>
Goal: <one sentence - what changes, on which table, for whom>
Status: scouting | planning | building | deployed | done

## Facts
<!-- sn-scout blocks pasted verbatim, one line per fact, no prose.
     field|type|table for every confirmed field; every count with its encoded query
     verbatim; the schema/src cache paths so the next agent greps instead of refetching. -->

## Plan
<!-- sn-plan's reply: record type + file path, the approach, edge cases, and
     anything sn-builder should not touch. -->

## Files
<!-- sn-builder's reply: one line per file - path, record settings from its header,
     and for a fix the expected count, LIMIT/BATCH and RUN_RULES choice. -->

## Run
<!-- What the user deployed and when, then sn logs: expected N, got M, and any error. -->
