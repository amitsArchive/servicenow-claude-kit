# Installs the ServiceNow read-only kit into a project. Idempotent: safe to re-run.
# Usage: install.ps1 [-Path <project>] [-Force] [-DryRun]
[CmdletBinding()]
param(
  [string]$Path = (Get-Location).Path,
  [switch]$Force,      # overwrite kit files that were changed locally
  [switch]$DryRun      # report what would change, write nothing
)
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'payload'
if (-not (Test-Path $src)) { Write-Error "payload not found next to install.ps1 ($src)"; exit 1 }
$root = (Resolve-Path -LiteralPath $Path).Path
$claude = Join-Path $root '.claude'
$n = @{ added = 0; updated = 0; same = 0; skipped = 0 }
function Say($mark, $msg) { Write-Output "$mark $msg" }
function Same($a, $b) {
  if (-not (Test-Path $b)) { return $false }
  (Get-FileHash -Algorithm SHA256 $a).Hash -eq (Get-FileHash -Algorithm SHA256 $b).Hash
}

Say '#' "target: $root$(if ($DryRun) { '   (dry run, nothing written)' })"

# ---- 1. kit files under .claude/
Get-ChildItem -Recurse -File $src | Where-Object { $_.Name -notin 'settings.json', 'CLAUDE.servicenow.md', 'CLAUDE.project.md' } | ForEach-Object {
  $rel = $_.FullName.Substring($src.Length + 1)
  $dst = Join-Path $claude $rel
  $show = '.claude/' + $rel.Replace([char]92, [char]47)
  if (Same $_.FullName $dst) { $n.same++; return }
  if ((Test-Path $dst) -and -not $Force) { Say '!' "$show differs from the kit - re-run with -Force to overwrite"; $n.skipped++; return }
  $verb = if (Test-Path $dst) { 'updated'; $n.updated++ } else { 'added'; $n.added++ }
  if (-not $DryRun) {
    New-Item -ItemType Directory -Force (Split-Path $dst -Parent) | Out-Null
    Copy-Item -Force $_.FullName $dst
  }
  Say '+' "$verb $show"
}

# ---- 2. settings.json: add the kit's hooks and default model, keeping anything already there
$kitS = Join-Path $src 'settings.json'
$dstS = Join-Path $claude 'settings.json'
if (-not (Test-Path $dstS)) {
  if (-not $DryRun) { New-Item -ItemType Directory -Force $claude | Out-Null; Copy-Item $kitS $dstS }
  Say '+' 'added .claude/settings.json (guard hook, lint hook, model: sonnet)'
  $n.added++
} else {
  # ReadAllText detects UTF-8; Get-Content -Raw in 5.1 reads ANSI and garbles non-ASCII on rewrite.
  $j = [IO.File]::ReadAllText($dstS) | ConvertFrom-Json
  $kit = [IO.File]::ReadAllText($kitS) | ConvertFrom-Json
  $cur = [IO.File]::ReadAllText($dstS)
  $changes = @()
  # A user's own model choice wins; only fill it in when absent.
  if (-not $j.PSObject.Properties['model']) { $j | Add-Member model $kit.model; $changes += "model: $($kit.model)" }
  if (-not $j.PSObject.Properties['hooks']) { $j | Add-Member hooks ([pscustomobject]@{}) }
  foreach ($ev in $kit.hooks.PSObject.Properties.Name) {
    foreach ($entry in @($kit.hooks.$ev)) {
      $script = [regex]::Match(($entry | ConvertTo-Json -Depth 10), '[\w-]+\.ps1').Value
      if ($cur -match [regex]::Escape($script)) { continue }
      if (-not $j.hooks.PSObject.Properties[$ev]) { $j.hooks | Add-Member $ev @() }
      $j.hooks.$ev = @($j.hooks.$ev) + $entry
      $changes += "$ev hook ($script)"
    }
  }
  if ($changes.Count) {
    if (-not $DryRun) {
      Copy-Item -Force $dstS "$dstS.bak"
      [IO.File]::WriteAllText($dstS, ($j | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding $false))
    }
    Say '~' ".claude/settings.json: added $($changes -join ', ') (backup: settings.json.bak)"
    $n.updated++
  } else {
    Say '=' '.claude/settings.json already has the kit hooks and a model'
    $n.same++
  }
}

# ---- 3. CLAUDE.md rules block
# The block sits between sn-kit markers, so a re-run replaces it whole and rule changes reach
# projects installed earlier. The user's first rule line (release / scope / JS mode) is kept.
$rules = ([IO.File]::ReadAllText((Join-Path $src 'CLAUDE.servicenow.md'))).TrimEnd() -replace '\r?\n', "`r`n"
$dstC = Join-Path $root 'CLAUDE.md'
$cur = if (Test-Path $dstC) { [IO.File]::ReadAllText($dstC) } else { '' }
$keyRe = '(?m)^- Instance release:.*$'
$blockRe = '(?s)<!-- sn-kit:begin.*?<!-- sn-kit:end -->'
# Installs from before the markers: the kit's own two sections, each up to the next "## " heading.
$legacyRe = '(?ms)^## ServiceNow(?: agents)?[ \t]*\r?$.*?(?=^## |\z)'
function KeepLine($old, $new) {
  $m = [regex]::Match($old, $keyRe)
  if (-not $m.Success -or $m.Value -match '<FILL IN>') { return $new }
  $new.Replace([regex]::Match($new, $keyRe).Value, $m.Value.TrimEnd())
}
$next = $null; $what = ''
if ($cur -match $blockRe) {
  $old = $Matches[0]
  $blk = KeepLine $old $rules
  if (($old -replace "`r", '') -eq ($blk -replace "`r", '')) { Say '=' 'CLAUDE.md ServiceNow block is current'; $n.same++ }
  else { $next = $cur.Replace($old, $blk); $what = 'replaced the ServiceNow block in CLAUDE.md, release line kept' }
} elseif ($cur -match '(?m)^## ServiceNow[ \t]*\r?$') {
  if (-not $Force) {
    Say '!' 'CLAUDE.md has the older ServiceNow rules - re-run with -Force to replace them (your release line is kept)'; $n.skipped++
  } else {
    $blk = KeepLine $cur $rules
    $first = [regex]::Match($cur, $legacyRe).Index
    $rest = [regex]::Replace($cur, $legacyRe, '')
    $next = $rest.Substring(0, $first) + $blk + "`r`n`r`n" + $rest.Substring($first).TrimStart()
    $what = 'replaced the older ServiceNow sections in CLAUDE.md with the marked block, release line kept'
  }
} else {
  $sep = if (-not $cur -or $cur.EndsWith("`n`n") -or $cur.EndsWith("`r`n`r`n")) { '' } elseif ($cur.EndsWith("`n")) { "`r`n" } else { "`r`n`r`n" }
  $next = $cur + $sep + $rules + "`r`n"; $what = 'added the ServiceNow block to CLAUDE.md'
}
# The project section holds the user's own facts, so it is added once, above the block, and never replaced.
$base = if ($next) { $next } else { $cur }
if ($base -notmatch '(?m)^## ServiceNow project[ \t]*\r?$') {
  $proj = ([IO.File]::ReadAllText((Join-Path $src 'CLAUDE.project.md'))).TrimEnd() -replace '\r?\n', "`r`n"
  $i = $base.IndexOf('<!-- sn-kit:begin')
  $next = if ($i -ge 0) { $base.Substring(0, $i) + $proj + "`r`n`r`n" + $base.Substring($i) } else { $base.TrimEnd() + "`r`n`r`n" + $proj + "`r`n" }
  $what = (@($what, 'added the ServiceNow project section to CLAUDE.md') | Where-Object { $_ }) -join '; '
}
if ($next) {
  if (-not $DryRun) {
    if (Test-Path $dstC) { Copy-Item -Force $dstC "$dstC.bak"; $what += ' (backup: CLAUDE.md.bak)' }
    [IO.File]::WriteAllText($dstC, $next.TrimEnd() + "`r`n", (New-Object Text.UTF8Encoding $false))
  }
  Say '~' $what
  $n.updated++
}

# ---- 4. .gitignore (only in a git repo)
if (Test-Path (Join-Path $root '.git')) {
  $gi = Join-Path $root '.gitignore'
  foreach ($line in '.claude/sn-cache/', '.claude/sn-work/', '.claude/sn-target') {
    if ((Test-Path $gi) -and ((Get-Content $gi) -contains $line)) {
      Say '=' ".gitignore already ignores $line"; $n.same++
    } else {
      if (-not $DryRun) {
        $raw = if (Test-Path $gi) { [IO.File]::ReadAllText($gi) } else { '' }
        $pre = if ($raw -and -not $raw.EndsWith("`n")) { "`r`n" } else { '' }
        [IO.File]::AppendAllText($gi, $pre + $line + "`r`n", (New-Object Text.UTF8Encoding $false))
      }
      Say '~' "added $line to .gitignore"
      $n.updated++
    }
  }
}

Say '#' "done: $($n.added) added, $($n.updated) updated, $($n.same) already current, $($n.skipped) skipped"

# ---- 5. what the user still has to do
$todo = @()
$cText = if (Test-Path $dstC) { [IO.File]::ReadAllText($dstC) } else { '' }
# In a dry run the rules block may not be there yet, and it would arrive with <FILL IN>.
$noSection = $cText -notmatch '(?m)^##\s+ServiceNow\s*$'
if (($DryRun -and $noSection) -or $cText -match '<FILL IN>') { $todo += 'fill in the <...> values in CLAUDE.md: the "## ServiceNow project" section and the release / scope / JavaScript mode line of the ServiceNow block' }
function EnvSet($v) { foreach ($s in 'Process', 'User', 'Machine') { if ([Environment]::GetEnvironmentVariable($v, $s)) { return $true } }; $false }
# Named instances (SN_INSTANCE_DEV, SN_INSTANCE_UAT, ...) count too; `sn target` checks their credentials.
$named = @('Process', 'User', 'Machine' | ForEach-Object { [Environment]::GetEnvironmentVariables($_).Keys } | Where-Object { $_ -match '^SN_INSTANCE_[A-Za-z0-9]+$' })
if (-not (EnvSet 'SN_INSTANCE') -and -not $named.Count) { $todo += 'set SN_INSTANCE  (setx SN_INSTANCE "..."), or SN_INSTANCE_DEV / SN_INSTANCE_UAT for several instances' }
if ((EnvSet 'SN_INSTANCE') -and -not (EnvSet 'SN_APIKEY') -and -not ((EnvSet 'SN_USER') -and (EnvSet 'SN_PASSWORD'))) { $todo += 'set SN_APIKEY  (setx SN_APIKEY "...") - or SN_USER and SN_PASSWORD' }
if ($named.Count) { Say '#' "named instances: $(($named | ForEach-Object { $_.Substring(12).ToLower() } | Sort-Object -Unique) -join ', ')  (switch with /sn-target <name>)" }
if ($todo | Where-Object { $_ -like 'set *' }) { $todo += 'restart Claude Code after setting the variables' }
if ($todo.Count) {
  Say '#' 'still to do:'
  $todo | ForEach-Object { Say ' -' $_ }
} else {
  Say '#' 'environment looks ready; smoke test:  & .claude/tools/sn.ps1 count incident "active=true" priority'
}
