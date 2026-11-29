# Live view of the loop: thinking, replies, tool calls, results, loop events. Ctrl-C closes the view, not the loop.
param([Parameter(Mandatory = $true)][string]$Project)
$log = Join-Path $Project "logs\all.jsonl"
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
if (-not (Test-Path $log)) { New-Item -ItemType File -Path $log | Out-Null }
function Short($s, $n) { if ($null -eq $s) { return "" }; $s = "$s"; if ($s.Length -gt $n) { $s.Substring(0, $n) } else { $s } }
Get-Content -Path $log -Tail 200 -Wait -Encoding UTF8 | ForEach-Object {
  $line = $_
  if (-not $line.Trim()) { return }
  try { $o = $line | ConvertFrom-Json } catch { Write-Host "[raw] $(Short $line 300)" -ForegroundColor Red; return }
  switch ($o.type) {
    "loop" { Write-Host "`n$($o.msg)" -ForegroundColor Yellow }
    "assistant" {
      foreach ($c in $o.message.content) {
        switch ($c.type) {
          "thinking" { Write-Host "[think] $($c.thinking)" -ForegroundColor DarkCyan }
          "text"     { Write-Host "[say] $($c.text)" -ForegroundColor White }
          "tool_use" { Write-Host "[tool] $($c.name) $(Short ($c.input | ConvertTo-Json -Compress -Depth 5) 300)" -ForegroundColor Green }
        }
      }
    }
    "user" {
      foreach ($c in $o.message.content) {
        if ($c.type -eq "tool_result") { Write-Host "[result] $(Short ($c.content | ConvertTo-Json -Compress -Depth 5) 300)" -ForegroundColor DarkGray }
      }
    }
    "result" { Write-Host "[done] $($o.subtype) turns=$($o.num_turns)" -ForegroundColor Magenta }
  }
}
