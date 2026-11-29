# Shared helpers for native-Windows inklingling (Windows PowerShell 5.1 compatible).
$ErrorActionPreference = "Continue"
$script:AppDir = Split-Path -Parent $PSScriptRoot
$script:CfgDir = Join-Path $env:APPDATA "inklingling"
$script:CfgFile = Join-Path $script:CfgDir "config.json"

function Get-InkConfig {
  if (-not (Test-Path $script:CfgFile)) { throw "No config at $($script:CfgFile). Run the installer first." }
  return Get-Content $script:CfgFile -Raw | ConvertFrom-Json
}

function Write-Utf8($path, $text) { [IO.File]::WriteAllText($path, ($text -replace "`r`n", "`n"), (New-Object System.Text.UTF8Encoding $false)) }

function Write-Ok($m)   { Write-Host $m -ForegroundColor Green }
function Write-Warn($m) { Write-Host $m -ForegroundColor Yellow }
function Write-Bad($m)  { Write-Host $m -ForegroundColor Red }

function Test-Server($cfg) {
  try { Invoke-RestMethod -Uri "$($cfg.BaseUrl)/v1/models" -TimeoutSec 3 | Out-Null; return $true } catch { return $false }
}

function Get-ModelList($cfg) {
  try {
    $r = Invoke-RestMethod -Uri "$($cfg.BaseUrl)/v1/models" -TimeoutSec 5
    return ($r.data | ForEach-Object { if ($_.status -and $_.status.value) { "$($_.id)=$($_.status.value)" } else { $_.id } }) -join ", "
  } catch { return "unreachable" }
}

function Get-ModelId($cfg) {
  if ($cfg.Model) { return $cfg.Model }
  try { return (Invoke-RestMethod -Uri "$($cfg.BaseUrl)/v1/models" -TimeoutSec 5).data[0].id } catch { return "" }
}

function Stop-Tree([int]$procId) {
  if ($procId -and (Get-Process -Id $procId -ErrorAction SilentlyContinue)) {
    & taskkill.exe /PID $procId /T /F 2>$null | Out-Null
  }
}

function Get-LoopPid($h) {
  $f = Join-Path $h "loop.pid"
  if (-not (Test-Path $f)) { return $null }
  $p = [int](Get-Content $f -Raw).Trim()
  if (Get-Process -Id $p -ErrorAction SilentlyContinue) { return $p } else { return $null }
}

function Add-LoopEvent($project, $msg) {
  $logs = Join-Path $project "logs"
  New-Item -ItemType Directory -Force -Path $logs | Out-Null
  $line = @{ type = "loop"; msg = $msg } | ConvertTo-Json -Compress
  [IO.File]::AppendAllText((Join-Path $logs "all.jsonl"), "$line`n", (New-Object System.Text.UTF8Encoding $false))
}

function Invoke-Unload($cfg) {
  if (-not $cfg.UnloadUrl) { return }
  if (-not (Test-Server $cfg)) { return }
  for ($i = 0; $i -lt 12; $i++) {
    try { $r = Invoke-RestMethod -Method Post -Uri $cfg.UnloadUrl -ContentType "application/json" -Body "{}" -TimeoutSec 10; $s = ($r | ConvertTo-Json -Compress) }
    catch { $s = $_.Exception.Message }
    Write-Host "unload: $s" -ForegroundColor DarkGray
    if ($s -notmatch "busy") { return }
    Start-Sleep 5
  }
  Write-Warn "Server still busy; something else may be using the model."
}

function Show-Gpu {
  if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
    $g = & nvidia-smi --query-gpu=memory.used,memory.total,utilization.gpu --format=csv,noheader 2>$null
    if ($g) { Write-Host "GPU:      $g" }
  }
}
