---
description: Show or switch the ServiceNow instance this project talks to (dev, uat, ...)
argument-hint: [name|none]
allowed-tools: PowerShell
---

Run, with the argument if one was given ($ARGUMENTS):

```
& .claude/tools/sn.ps1 target $ARGUMENTS
```

Relay its one or two lines as-is. If it says `SN_INSTANCE_<NAME> is not set` or `credentials MISSING`, tell the user
to run `setx` for that variable in their own terminal (never set or read credential variables yourself); no restart is needed.
After a switch, note that cached schema and scripts are kept per instance, so nothing needs clearing.
