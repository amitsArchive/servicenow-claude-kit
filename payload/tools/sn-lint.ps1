# Mechanical checks for ServiceNow scripts: zero tokens, so the reviewer only judges logic.
# Usage: sn-lint.ps1 <file.js> [...]     -> prints "path:line [ERROR|WARN] rule - message"; exit 1 on errors
#        sn-lint.ps1 -Hook                -> PostToolUse: lints the written file under src/ or fixes/; exit 2 on errors
param([switch]$Hook, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Files)

# Blanks comments (and, for $code, string contents) but keeps newlines so line numbers survive.
function Split-Js([string]$t) {
  $code = New-Object Text.StringBuilder $t.Length
  $noCom = New-Object Text.StringBuilder $t.Length
  $tpl = @()
  $line = 1; $i = 0; $n = $t.Length; $state = 'code'; $q = ''
  # No `continue` here: inside a PowerShell switch it only leaves the switch, which skipped characters.
  while ($i -lt $n) {
    $c = $t[$i]; $d = if ($i + 1 -lt $n) { $t[$i + 1] } else { [char]0 }
    $adv = 1
    if ($c -eq "`n") { $line++ }
    $blank = if ($c -eq "`n") { "`n" } else { ' ' }
    if ($state -eq 'code') {
      if ($c -eq '/' -and ($d -eq '/' -or $d -eq '*')) {
        $state = if ($d -eq '/') { 'line' } else { 'block' }
        [void]$code.Append('  '); [void]$noCom.Append('  '); $adv = 2
      } elseif ($c -eq "'" -or $c -eq '"' -or $c -eq '`') {
        $state = 'str'; $q = $c; if ($c -eq '`') { $tpl += $line }
        [void]$code.Append($c); [void]$noCom.Append($c)
      } else { [void]$code.Append($c); [void]$noCom.Append($c) }
    } elseif ($state -eq 'line') {
      if ($c -eq "`n") { $state = 'code' }
      [void]$code.Append($blank); [void]$noCom.Append($blank)
    } elseif ($state -eq 'block') {
      if ($c -eq '*' -and $d -eq '/') { $state = 'code'; [void]$code.Append('  '); [void]$noCom.Append('  '); $adv = 2 }
      else { [void]$code.Append($blank); [void]$noCom.Append($blank) }
    } else {
      if ($c -eq '\' -and $i + 1 -lt $n) {
        if ($d -eq "`n") { $line++; [void]$code.Append(" `n") } else { [void]$code.Append('  ') }
        [void]$noCom.Append($c); [void]$noCom.Append($d); $adv = 2
      } elseif ($c -eq $q) { $state = 'code'; [void]$code.Append($c); [void]$noCom.Append($c) }
      else { [void]$code.Append($blank); [void]$noCom.Append($c) }
    }
    $i += $adv
  }
  @{ code = $code.ToString(); noCom = $noCom.ToString(); tpl = $tpl }
}

function Get-JsMode([string]$start) {
  $dir = Split-Path ([IO.Path]::GetFullPath($start)) -Parent
  while ($dir) {
    $cm = Join-Path $dir 'CLAUDE.md'
    if (Test-Path $cm) { $m = [regex]::Match([IO.File]::ReadAllText($cm), 'JavaScript mode:\s*(ES\d+)'); if ($m.Success) { return $m.Groups[1].Value } }
    $parent = Split-Path $dir -Parent; if ($parent -eq $dir) { break }; $dir = $parent
  }
  'ES5'   # unknown -> the stricter mode
}

function Test-SnFile([string]$path) {
  $out = New-Object Collections.Generic.List[string]
  $raw = [IO.File]::ReadAllText($path)
  $s = Split-Js $raw
  $codeLines = $s.code -split "`n"; $ncLines = $s.noCom -split "`n"
  $show = $path
  function Add($ln, $sev, $rule, $msg) { $out.Add("${show}:$ln [$sev] $rule - $msg") }
  function Each($lines, $re, $sev, $rule, $msg) { for ($k = 0; $k -lt $lines.Count; $k++) { if ($lines[$k] -match $re) { Add ($k + 1) $sev $rule $msg } } }

  $isFix = $path -match '[\\/]fixes[\\/]'
  $isClient = $raw -match '(?m)^\s*//\s*sys_script_client\b' -or $path -match '(?i)([\\/](client[_-]?scripts?|sys_script_client)[\\/]|[\\/]client\.js$)'
  $isBeforeBR = $raw -match '(?m)^\s*//\s*sys_script\s*\|[^|\r\n]*\|\s*before\b'

  # fixes/ are background scripts: they run in global scope, which is ES5 whatever the scoped app declares.
  if ((Get-JsMode $path) -eq 'ES5' -or $isFix) {
    Each $codeLines '(^|[^\w$.])(let|const)\s+[\w$\[{]' 'ERROR' 'es5' 'let/const not allowed (ES5); use var'
    Each $codeLines '=>' 'ERROR' 'es5' 'arrow function not allowed (ES5)'
    foreach ($l in $s.tpl) { Add $l 'ERROR' 'es5' 'template string not allowed (ES5); concatenate' }
  }

  $writes = $s.code -match '\.(update|insert|deleteRecord|deleteMultiple|updateMultiple)\s*\('
  # Only background scripts get DRY_RUN; a business rule or widget that writes is deployed code, not a run.
  if ($isFix -and $writes -and $s.code -notmatch '\bvar\s+DRY_RUN\s*=\s*true\s*;') {
    Add 1 'ERROR' 'dry-run' 'script writes records but has no "var DRY_RUN = true;"'
  }
  Each $codeLines '\.deleteMultiple\s*\(' 'ERROR' 'delete-multiple' 'use deleteRecord() in a loop with a LIMIT'
  if ($isFix) { Each $codeLines '\.updateMultiple\s*\(' 'ERROR' 'update-multiple' 'use update() in a loop with a LIMIT' }
  if ($isBeforeBR) { Each $codeLines '\bcurrent\.update\s*\(' 'ERROR' 'before-update' 'never current.update() in a before rule; just set fields' }
  Each $codeLines '\bgs\.sleep\s*\(' 'ERROR' 'sleep' 'no gs.sleep in platform scripts'
  if ($isClient) {
    Each $codeLines '\bnew\s+GlideRecord\b' 'ERROR' 'client-gliderecord' 'no GlideRecord on the client; use g_scratchpad or GlideAjax'
    Each $codeLines '\.getReference\s*\(\s*[^,()]*\)' 'ERROR' 'sync-getreference' 'getReference needs a callback'
    Each $codeLines '\.getXMLWait\s*\(' 'ERROR' 'sync-ajax' 'use getXMLAnswer with a callback'
  } elseif (-not $isFix) {
    # Fixes run as admin in Scripts - Background, where plain GlideRecord is the right choice.
    Each $codeLines '\bnew\s+GlideRecord\s*\(' 'WARN' 'secure-read' 'prefer GlideRecordSecure in scoped code so ACLs apply'
  }
  Each $codeLines '\bgs\.log\s*\(' 'WARN' 'gs-log' 'use gs.info/gs.warn/gs.error with a [ScriptName] prefix, not gs.log'
  Each $ncLines '[''"][0-9a-f]{32}[''"]' 'WARN' 'sys-id' 'hard-coded sys_id; use a system property'
  Each $codeLines '\.getRowCount\s*\(' 'WARN' 'row-count' 'use GlideAggregate for counts'
  if ($isFix -and $writes -and $s.code -match 'addEncodedQuery' -and $s.code -notmatch 'isValidEncodedQuery') {
    Add 1 'WARN' 'query-check' 'writes with an encoded query but never calls isValidEncodedQuery'
  }
  $out
}

if ($Hook) {
  try {
    $in = [Console]::In.ReadToEnd() | ConvertFrom-Json
    $f = [string]$in.tool_input.file_path
    if ($f -notmatch '(?i)[\\/](src|fixes)[\\/].*\.js$' -or -not (Test-Path -LiteralPath $f)) { exit 0 }
    $errs = @(Test-SnFile $f | Where-Object { $_ -match '\[ERROR\]' })
    if ($errs.Count) { [Console]::Error.WriteLine("sn-lint found problems; fix them before replying:`n" + ($errs -join "`n")); exit 2 }
  } catch { }   # a linter crash must not block editing
  exit 0
}

if (-not $Files) { 'usage: sn-lint.ps1 <file.js> [...]'; exit 0 }
$all = @(); foreach ($f in $Files) { foreach ($p in (Resolve-Path $f -ErrorAction SilentlyContinue)) { $all += Test-SnFile $p.Path } }
if ($all.Count) { $all } else { 'sn-lint: no issues' }
if ($all -match '\[ERROR\]') { exit 1 }
exit 0
