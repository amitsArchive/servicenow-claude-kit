# PreToolUse guard: instance calls go through sn.ps1 (GET only, field list, row cap), and the
# API secrets are never read into the transcript. This is a speed bump, not the security
# boundary: the snc_read_only role on the API user is what actually blocks writes.
# Fails closed: any error here blocks the command (exit 1 would let it run).
try {
  $in = [Console]::In.ReadToEnd() | ConvertFrom-Json
  $c = [string]$in.tool_input.command
  $cwd = if ($in.cwd) { [string]$in.cwd } else { (Get-Location).Path }

  $rest = '(?i)/api/(now|global)\b|/api/(sn|x)_|service-now\.com|\.do\?(JSONv2|JSON|SOAP|XML|CSV)|xmlhttp\.do'
  $secret = '(?i)SN_APIKEY|SN_PASSWORD'
  $envDump = '(?i)\b(gci|ls|dir|get-childitem|get-item)\s+env:|GetEnvironmentVariables|\bprintenv\b|(^|[;&|]\s*)(env|set|export -p)\s*($|[;&|])'
  $web = '(?i)invoke-restmethod|invoke-webrequest|\birm\b|\biwr\b|\bcurl\b|\bwget\b|webclient|httpclient|\brequests\.|\bfetch\(|urllib|http\.client|axios'
  $block = 'Blocked: call the instance through .claude/tools/sn.ps1 (query|get|count|schema|src|logs), not raw REST. Writes are done by the user, not from here.'

  function Deny($msg) { [Console]::Error.WriteLine($msg); exit 2 }
  function Check($text, $where) {
    if ($text -match $rest) { Deny "$block ($where)" }
    if ($text -match $secret) { Deny "Blocked: do not read SN_APIKEY or SN_PASSWORD; sn.ps1 reads them itself. ($where)" }
    if ($text -match 'SN_INSTANCE' -and $text -match $web) { Deny "$block ($where)" }
  }

  Check $c 'command'
  if ($c -match $envDump) { Deny 'Blocked: dumping environment variables would expose SN_APIKEY.' }

  # Scripts the command runs: a written-then-executed file would otherwise slip past.
  $trusted = @([IO.Path]::GetFullPath((Join-Path $env:USERPROFILE '.claude\servicenow-kit')))
  foreach ($root in @($env:CLAUDE_PROJECT_DIR, $cwd) | Where-Object { $_ }) {
    $trusted += [IO.Path]::GetFullPath((Join-Path $root '.claude\tools\sn.ps1'))
    $trusted += [IO.Path]::GetFullPath((Join-Path $root '.claude\hooks\sn-guard.ps1'))
  }
  foreach ($m in [regex]::Matches($c, '(?i)[^\s"''&;|<>()]+\.(ps1|psm1|py|js|mjs|cjs|ts|sh|bat|cmd)\b')) {
    $p = $m.Value -replace '^\$env:USERPROFILE', $env:USERPROFILE -replace '^~', $env:USERPROFILE
    $full = if ([IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $cwd $p }
    try { $full = [IO.Path]::GetFullPath($full) } catch { continue }
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
    if ($trusted | Where-Object { $full -eq $_ -or $full.StartsWith($_ + '\', [StringComparison]::OrdinalIgnoreCase) }) { continue }
    Check ([IO.File]::ReadAllText($full)) $m.Value
  }
  exit 0
} catch {
  [Console]::Error.WriteLine("sn-guard error, blocking to be safe: $($_.Exception.Message)")
  exit 2
}
