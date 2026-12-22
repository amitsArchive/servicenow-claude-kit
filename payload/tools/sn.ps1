# Read-only ServiceNow wrapper: GET only, mandatory field list, capped compact output.
# Env: SN_INSTANCE plus SN_APIKEY (preferred) or SN_USER + SN_PASSWORD. SN_DRYRUN=1 prints the URL instead of calling.
# Several instances: SN_INSTANCE_UAT / SN_APIKEY_UAT etc., chosen with `sn target uat` (stored in .claude/sn-target).
param(
  [Parameter(Position = 0)][string]$Cmd,
  [Parameter(Position = 1, ValueFromRemainingArguments = $true)][object[]]$Rest
)
$ErrorActionPreference = 'Stop'
$MaxLimit = 100
$CellMax = 200
$ClaudeDir = Split-Path $PSScriptRoot -Parent
$TargetFile = Join-Path $ClaudeDir 'sn-target'
# User scope is read from the registry each call, so `setx` and target switches work without restarting Claude Code.
function EnvVal($name) {
  $v = [Environment]::GetEnvironmentVariable($name, 'Process')
  if (-not $v) { $v = [Environment]::GetEnvironmentVariable($name, 'User') }
  $v
}
$Target = if ($env:SN_TARGET) { $env:SN_TARGET } elseif (Test-Path $TargetFile) { ([IO.File]::ReadAllText($TargetFile)).Trim() } else { '' }
$Sfx = if ($Target) { '_' + $Target.ToUpper() } else { '' }
# Per-target cache: DEV and UAT can differ in fields and scripts.
$CacheDir = if ($Target) { Join-Path $ClaudeDir "sn-cache\$($Target.ToLower())" } else { Join-Path $ClaudeDir 'sn-cache' }

# PowerShell turns a bare a,b,c argument into an array; rejoin it.
$a = @($Rest | ForEach-Object { if ($_ -is [array]) { $_ -join ',' } else { [string]$_ } })
function Arg($i, $default) { if ($a.Count -gt $i -and $a[$i] -ne '') { $a[$i] } else { $default } }
function Fail($msg) { [Console]::Error.WriteLine("sn: $msg"); exit 1 }
# Names go into the URL path, so anything else (../, ?, /) could reach other GET endpoints.
function Need($v, $what, $re) { if ([string]$v -notmatch $re) { Fail "invalid $what '$v'" } }
$NameRe = '^[A-Za-z0-9_]+$'
$FieldsRe = '^[A-Za-z0-9_.]+(,[A-Za-z0-9_.]+)*$'
$SysIdRe = '^[0-9a-f]{32}$'
function Limit($v, $default) { [Math]::Max(1, [Math]::Min([int](Arg $v $default), $MaxLimit)) }

function Usage {
  @'
sn query  <table> <encodedQuery> <fields> [limit=20]
sn get    <table> <sys_id> <fields>   -> a single field prints whole (no 200-char cap)
sn count  <table> [encodedQuery] [groupByField]
sn schema <table> [f1,f2,...] [refresh]  -> those fields as field|type|reference|max|mandatory|table, then MISSING: list
sn src    <table> <name|sys_id> [f1,f2,...=script]  -> saves each field to a file, prints the paths
sn logs   [minutes=5] [sourceContains] [rows=100]  -> grouped: count|level|source|message|first|last|sys_id
sn target [name|none]                -> show or switch instance (uses SN_INSTANCE_<NAME>, SN_APIKEY_<NAME>)
Fields may dot-walk (assigned_to.name). Max limit 100.
'@
}

function Get-Host($sfx) {
  $i = EnvVal "SN_INSTANCE$sfx"
  if (-not $i) { return $null }
  $i = $i -replace '^https?://', '' -replace '/+$', ''
  if ($i -notmatch '\.') { $i = "$i.service-now.com" }
  $i
}

function Invoke-Sn($path, $params) {
  if ($Target -and $Target -notmatch '^[A-Za-z0-9]+$') { Fail "invalid target '$Target' in $TargetFile" }
  $inst = Get-Host $Sfx
  if (-not $inst) { Fail "SN_INSTANCE$Sfx not set$(if ($Target) { " (target '$Target'; switch with: sn target <name>)" })" }
  $apikey = EnvVal "SN_APIKEY$Sfx"; $user = EnvVal "SN_USER$Sfx"; $pass = EnvVal "SN_PASSWORD$Sfx"
  $qs = ($params.GetEnumerator() | ForEach-Object { "$($_.Key)=$([uri]::EscapeDataString([string]$_.Value))" }) -join '&'
  $url = "https://${inst}/${path}?${qs}"
  if ($env:SN_DRYRUN -eq '1') { [Console]::Out.WriteLine("GET $url"); exit 0 }
  # API key wins: instances that enforce MFA reject password-only API logins.
  $headers = @{ Accept = 'application/json' }
  if ($apikey) {
    $headers['x-sn-apikey'] = $apikey
  } elseif ($user -and $pass) {
    $headers.Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${user}:${pass}"))
  } else {
    Fail "set SN_APIKEY$Sfx, or SN_USER$Sfx and SN_PASSWORD$Sfx"
  }
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  try {
    (Invoke-RestMethod -Method Get -Uri $url -Headers $headers).result
  } catch {
    $code = ''
    if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
    $detail = [string]$_.ErrorDetails.Message
    if (-not $detail -and $_.Exception.Response) {
      # Windows PowerShell 5.1 leaves ErrorDetails empty; read the body directly.
      $s = $_.Exception.Response.GetResponseStream(); $s.Position = 0
      $detail = (New-Object IO.StreamReader $s).ReadToEnd() -replace '\s+', ' '
    }
    if ($detail.Length -gt 300) { $detail = $detail.Substring(0, 300) }
    Fail "HTTP $code $($_.Exception.Message) $detail"
  }
}

function Cell($row, $f) {
  $p = $row.PSObject.Properties[$f]
  if (-not $p) { return '' }
  $v = ([string]$p.Value) -replace '\s+', ' ' -replace '\|', '/'
  if ($v.Length -gt $CellMax) { $v = $v.Substring(0, $CellMax) + '...' }
  $v
}

function Out-Rows($rows, $fields, $limit) {
  $rows = @($rows | Where-Object { $null -ne $_ })   # an empty result arrives as $null, not as an empty array
  $fl = $fields -split ','
  Write-Output ($fl -join '|')
  foreach ($r in $rows) { Write-Output (($fl | ForEach-Object { Cell $r $_ }) -join '|') }
  $note = ''
  if ($rows.Count -ge $limit) { $note = ' - limit reached, more may exist; narrow the query or use count' }
  Write-Output "-- $($rows.Count) rows$note"
}

function TableParams($query, $fields, $limit) {
  [ordered]@{
    sysparm_query                  = $query
    sysparm_fields                 = $fields
    sysparm_limit                  = $limit
    sysparm_exclude_reference_link = 'true'
    sysparm_display_value          = 'false'
  }
}

switch ($Cmd) {
  'query' {
    $table = Arg 0; $query = Arg 1 ''; $fields = Arg 2
    if (-not $table -or -not $fields) { Fail 'usage: sn query <table> <encodedQuery> <fields> [limit]' }
    Need $table 'table' $NameRe; Need $fields 'field list' $FieldsRe
    $limit = Limit 3 20
    Out-Rows (Invoke-Sn "api/now/table/$table" (TableParams $query $fields $limit)) $fields $limit
  }
  'get' {
    $table = Arg 0; $id = Arg 1; $fields = Arg 2
    if (-not $table -or -not $id -or -not $fields) { Fail 'usage: sn get <table> <sys_id> <fields>' }
    Need $table 'table' $NameRe; Need $id 'sys_id' $SysIdRe; Need $fields 'field list' $FieldsRe
    $r = Invoke-Sn "api/now/table/$table/$id" (TableParams '' $fields 1)
    $fl = $fields -split ','
    # one field prints whole: `get` is the way back from Cell's 200-char cap (a stack trace, a long script).
    if ($fl.Count -eq 1) {
      $p1 = $r.PSObject.Properties[$fl[0]]
      Write-Output $(if ($p1) { [string]$p1.Value } else { '' })
      exit 0
    }
    foreach ($f in $fl) { Write-Output "${f}: $(Cell $r $f)" }
  }
  'count' {
    $table = Arg 0; $query = Arg 1 ''; $group = Arg 2 ''
    if (-not $table) { Fail 'usage: sn count <table> [encodedQuery] [groupByField]' }
    Need $table 'table' $NameRe
    $p = [ordered]@{ sysparm_count = 'true'; sysparm_query = $query }
    if ($group) { Need $group 'group field' $FieldsRe; $p.sysparm_group_by = $group; $p.sysparm_display_value = 'true' }
    $r = Invoke-Sn "api/now/stats/$table" $p
    if ($group) {
      $groups = @($r | Where-Object { $null -ne $_ })
      foreach ($g in ($groups | Select-Object -First $MaxLimit)) { Write-Output "$($g.groupby_fields[0].value)|$($g.stats.count)" }
      if ($groups.Count -gt $MaxLimit) { Write-Output "-- showing $MaxLimit of $($groups.Count) groups; group by a field with fewer values or narrow the query" }
    } else {
      Write-Output "count=$($r.stats.count)"
    }
  }
  'schema' {
    $table = Arg 0
    if (-not $table) { Fail 'usage: sn schema <table> [field,field,...] [refresh]' }
    Need $table 'table' $NameRe
    $want = ''; $refresh = $false
    foreach ($x in @((Arg 1 ''), (Arg 2 ''))) { if ($x -eq 'refresh') { $refresh = $true } elseif ($x) { $want = $x } }
    if ($want) { Need $want 'field list' $FieldsRe }
    $file = Join-Path $CacheDir "schema\$table.txt"
    if ($refresh -or -not (Test-Path $file)) {
      $lines = @(); $notes = @(); $t = $table; $depth = 0
      while ($t -and $depth -lt 10) {
        $rows = @(Invoke-Sn 'api/now/table/sys_dictionary' (TableParams "name=$t^elementISNOTEMPTY^ORDERBYelement" 'element,internal_type,reference,max_length,mandatory' 500) | Where-Object { $null -ne $_ })
        if ($rows.Count -ge 500) { $notes += "# WARNING: $t hit the 500-row cap; fields after '$($rows[-1].element)' are missing" }
        foreach ($r in $rows) { $lines += "$($r.element)|$($r.internal_type)|$($r.reference)|$($r.max_length)|$($r.mandatory)|$t" }
        $parent = Invoke-Sn 'api/now/table/sys_db_object' (TableParams "name=$t" 'super_class.name' 1)
        $t = @($parent)[0].'super_class.name'
        $depth++
      }
      # A mistyped table returns nothing; caching that would answer "0 fields" until refresh.
      if ($lines.Count -eq 0) { Fail "no fields found for table '$table' - check the name (sys_db_object)" }
      New-Item -ItemType Directory -Force (Split-Path $file -Parent) | Out-Null
      $stamp = "# fetched $([DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')) table=$table"
      @($stamp) + $notes + $lines | Set-Content -Encoding utf8 $file
    }
    $cached = @(Get-Content $file)
    # the fetch stamp makes a stale cache visible
    foreach ($h in ($cached | Where-Object { $_ -match '^#' })) { Write-Output $h }
    $defs = @($cached | Where-Object { $_ -notmatch '^#' })
    if (-not $want) {
      Write-Output "cached: $file ($($defs.Count) fields) - name the fields to print them: sn schema $table f1,f2"
      exit 0
    }
    # Print only the asked-for fields: one call instead of schema + grep, and an explicit MISSING list.
    $missing = @()
    foreach ($f in @($want -split ',' | ForEach-Object { ($_ -split '\.')[0] } | Select-Object -Unique)) {
      $hit = @($defs | Where-Object { $_.StartsWith("$f|") })
      if ($hit.Count) { $hit | ForEach-Object { Write-Output $_ } } else { $missing += $f }
    }
    if ($missing.Count) { Write-Output "MISSING: $($missing -join ',') (not on $table or its parents; add 'refresh' if the table changed)" }
  }
  'src' {
    $table = Arg 0; $key = Arg 1; $field = Arg 2 'script'
    if (-not $table -or -not $key) { Fail 'usage: sn src <table> <name|sys_id> [field,field,...]' }
    Need $table 'table' $NameRe; Need $field 'field list' '^[A-Za-z0-9_]+(,[A-Za-z0-9_]+)*$'
    # `^` would append conditions to the encoded query.
    if ($key -match '\^') { Fail "invalid name '$key'" }
    $flds = @($field -split ',')
    $byId = $key -match $SysIdRe
    $q = if ($byId) { "sys_id=$key" } else { "name=$key" }
    $rows = @(Invoke-Sn "api/now/table/$table" (TableParams $q "sys_id,name,$field" 5) | Where-Object { $null -ne $_ })
    # ServiceNow ignores conditions on unknown fields, so a table without `name` returns arbitrary rows.
    if (-not $byId) { $rows = @($rows | Where-Object { [string]$_.name -eq $key }) }
    if ($rows.Count -eq 0) { Fail "no $table record matches $q (if the table has no 'name' field, pass the sys_id)" }
    if ($rows.Count -gt 1) {
      Write-Output "ambiguous: $($rows.Count) records named '$key'. Re-run with a sys_id:"
      foreach ($r in $rows) { Write-Output "$($r.sys_id)|$($r.name)" }
      exit 1
    }
    $r = $rows[0]
    $absent = @($flds | Where-Object { -not $r.PSObject.Properties[$_] })
    if ($absent.Count) { Fail "$table has no field '$($absent -join ',')' (sys_ui_policy uses script_true / script_false)" }
    $safe = ([string]$r.name) -replace '[^\w\-]', '_'
    New-Item -ItemType Directory -Force (Join-Path $CacheDir 'src') | Out-Null
    # One call for every script field of a record (a widget has five).
    foreach ($f in $flds) {
      $ext = switch ($f) { 'template' { 'html' } 'css' { 'scss' } default { 'js' } }
      $file = Join-Path $CacheDir "src\$table.$safe.$f.$ext"
      $v = [string]$r.$f
      [IO.File]::WriteAllText($file, $v, (New-Object Text.UTF8Encoding $false))
      Write-Output "saved: $file ($(if ($v) { ($v -split "`n").Count } else { 0 }) lines)"
    }
    Write-Output "sys_id=$($r.sys_id)"
  }
  'logs' {
    $min = [Math]::Max(1, [int](Arg 0 5)); $src = Arg 1 ''; $limit = Limit 2 100
    if ($src -match '\^') { Fail "invalid source filter '$src'" }
    $q = "sys_created_onRELATIVEGT@minute@ago@$min"
    if ($src) { $q += "^sourceLIKE$src" }
    $q += '^ORDERBYDESCsys_created_on'
    $rows = @(Invoke-Sn 'api/now/table/syslog' (TableParams $q 'sys_created_on,level,source,message,sys_id' $limit) | Where-Object { $null -ne $_ })
    # Group repeats: key on the message with ids and numbers masked, show the newest text.
    # Rows arrive newest first, so the first row of a group is its `last` and its sys_id is the one to `sn get`.
    $groups = [ordered]@{}
    foreach ($r in $rows) {
      $msg = Cell $r 'message'; $srcName = Cell $r 'source'
      $k = "$($r.level)|$srcName|" + ($msg -replace '[0-9a-f]{32}', '<id>' -replace '\d+', '#')
      $t = ([string]$r.sys_created_on) -replace '^\S+\s+', ''
      if ($groups.Contains($k)) { $groups[$k].n++; $groups[$k].first = $t }
      else { $groups[$k] = @{ n = 1; level = $r.level; src = $srcName; msg = $msg; first = $t; last = $t; id = $r.sys_id } }
    }
    $show = 30
    Write-Output 'count|level|source|message|first|last|sys_id'
    foreach ($g in @($groups.Values) | Select-Object -First $show) { Write-Output "$($g.n)|$($g.level)|$($g.src)|$($g.msg)|$($g.first)|$($g.last)|$($g.id)" }
    $note = ''
    if ($groups.Count -gt $show) { $note += "; $($groups.Count - $show) more groups not shown - narrow the source" }
    if ($rows.Count -ge $limit) { $note += '; row limit reached, older rows not read - narrow the window' }
    Write-Output "-- $($rows.Count) rows in $($groups.Count) groups, last $min min$note"
  }
  'target' {
    $want = Arg 0 ''
    if ($want -in 'none', 'default') {
      if (Test-Path $TargetFile) { Remove-Item $TargetFile }
      $Target = ''; $Sfx = ''
    } elseif ($want) {
      Need $want 'target' '^[A-Za-z0-9]+$'
      $s = '_' + $want.ToUpper()
      if (-not (Get-Host $s)) { Fail "SN_INSTANCE$s is not set; create it first: setx SN_INSTANCE$s ""<instance>""" }
      [IO.File]::WriteAllText($TargetFile, $want.ToLower())
      $Target = $want.ToLower(); $Sfx = $s
    }
    $keyState = if ((EnvVal "SN_APIKEY$Sfx") -or ((EnvVal "SN_USER$Sfx") -and (EnvVal "SN_PASSWORD$Sfx"))) { 'credentials set' } else { "credentials MISSING (SN_APIKEY$Sfx)" }
    $name = if ($Target) { $Target } else { '(default: SN_INSTANCE)' }
    $hostName = Get-Host $Sfx; if (-not $hostName) { $hostName = 'not set' }
    Write-Output "target: $name -> $hostName, $keyState"
    $names = @()
    foreach ($scope in 'Process', 'User') {
      foreach ($k in [Environment]::GetEnvironmentVariables($scope).Keys) { if ($k -match '^SN_INSTANCE_([A-Za-z0-9]+)$') { $names += $Matches[1].ToLower() } }
    }
    $names = @($names | Sort-Object -Unique)
    if ($names.Count) { Write-Output "available: $($names -join ', ')" }
  }
  default { Usage }
}
