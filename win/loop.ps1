# inklingling loop for native Windows. Started by `inklingling start` from a snapshot copy.
param([Parameter(Mandatory = $true)][string]$Project)
. (Join-Path $PSScriptRoot "common.ps1")
$cfg = Get-InkConfig
$P = (Resolve-Path $Project).Path
Set-Location $P
try { $host.UI.RawUI.WindowTitle = "inklingling loop - $P" } catch {}
$H = Join-Path $P ".harness"
New-Item -ItemType Directory -Force -Path $H, (Join-Path $P "logs") | Out-Null
Set-Content -Path (Join-Path $H "loop.pid") -Value $PID
try { (Get-Process -Id $PID).PriorityClass = "BelowNormal" } catch {}

$model = Get-ModelId $cfg
$env:CLAUDE_CONFIG_DIR = $cfg.ClaudeConfigDir
$env:ANTHROPIC_BASE_URL = $cfg.BaseUrl
$env:ANTHROPIC_AUTH_TOKEN = $cfg.AuthToken
$env:ANTHROPIC_MODEL = $model
$env:ANTHROPIC_SMALL_FAST_MODEL = $model
$env:CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1"
$env:MAX_THINKING_TOKENS = "$($cfg.ThinkingTokens)"

function Get-InboxTop {
  $f = Join-Path $P "INBOX.md"
  if (-not (Test-Path $f)) { return "" }
  $on = $false; $n = 0; $out = @()
  foreach ($l in (Get-Content $f)) {
    if ($l -match '^## Open') { $on = $true; continue }
    if ($l -match '^## ') { $on = $false }
    if (-not $on) { continue }
    if ($l -match '^- \[ \]') { $n++ }
    if ($n -eq 1) { $out += $l }
  }
  return (($out -join "`n").Trim())
}

$stopF = Join-Path $H "STOP"; $pauseF = Join-Path $H "PAUSE"; $intF = Join-Path $H "interrupted"
$iterF = Join-Path $H "iteration"; $iterPidF = Join-Path $H "iter.pid"
$allLog = Join-Path $P "logs\all.jsonl"
$failF = Join-Path $P "logs\last-fail.txt"; $smokeF = Join-Path $P "logs\smoke.txt"

& git rev-parse -q --verify last-good 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { & git tag -f last-good 2>$null | Out-Null }
$i = 0; if (Test-Path $iterF) { $i = [int](Get-Content $iterF -Raw).Trim() }
Add-LoopEvent $P "loop started (model: $model)"

while (-not (Test-Path $stopF)) {
  if (Test-Path $pauseF) {
    Add-LoopEvent $P "paused"
    while ((Test-Path $pauseF) -and -not (Test-Path $stopF)) { Start-Sleep 5 }
    if (Test-Path $stopF) { break }
    Add-LoopEvent $P "resumed"
  }

  $i++; Set-Content -Path $iterF -Value $i
  $kind = if ($cfg.CriticEvery -gt 0 -and ($i % $cfg.CriticEvery) -eq 0) { "critic" } else { "build" }
  $prompt = Get-Content (Join-Path $H "prompts\$kind.md") -Raw
  $item = if ($kind -eq "build") { Get-InboxTop } else { "" }
  if ($item) {
    $prompt = "THIS ITERATION'S TASK is the top open item in INBOX.md, from the project owner. Do exactly this, nothing from CRITIQUE.md or the phase list (only exception: if logs/last-fail.txt exists, fix that first, then this item):`n`n$item`n`nIf it's too big to finish and pass the smoke gate in one iteration, split it: replace it in INBOX.md's Open section with smaller '- [ ]' items (same date), do the first one completely, and leave the rest open for the next iterations. When an item is done and verified, move it under '## Done' with the date and what you changed.`n`n$prompt"
  }
  if (Test-Path $intF) {
    $prompt = "NOTE: the previous iteration was interrupted (paused or stopped) before it finished. Check git status and git diff first: finish that work or discard it with git checkout, then continue.`n`n$prompt"
    Remove-Item $intF -Force
  }
  $promptF = Join-Path $H "current-prompt.txt"
  Write-Utf8 $promptF $prompt
  Add-LoopEvent $P "=== iteration $i ($kind) $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ==="
  if ($item) { $first = ($item -split "`n")[0]; if ($first.Length -gt 120) { $first = $first.Substring(0, 120) }; Add-LoopEvent $P "inbox task: $first" }

  $inner = "type `"$promptF`" | claude -p --dangerously-skip-permissions --permission-mode bypassPermissions --output-format stream-json --verbose >> `"$allLog`" 2>&1"
  $proc = Start-Process -FilePath "cmd.exe" -ArgumentList "/c", $inner -WorkingDirectory $P -WindowStyle Hidden -PassThru
  Set-Content -Path $iterPidF -Value $proc.Id
  $finished = $proc.WaitForExit([int]$cfg.IterTimeoutMinutes * 60 * 1000)
  if (-not $finished) { Stop-Tree $proc.Id; Add-LoopEvent $P "iteration $i timed out" }
  Remove-Item $iterPidF -Force -ErrorAction SilentlyContinue

  if ((Test-Path $pauseF) -or (Test-Path $stopF)) {
    New-Item -ItemType File -Force -Path $intF | Out-Null
    Add-LoopEvent $P "iteration $i interrupted"
    continue
  }

  & git add -A 2>$null | Out-Null
  & git commit -qm "auto: iteration $i ($kind)" 2>$null | Out-Null

  $smokeOk = $true
  if (Test-Path (Join-Path $P "package.json")) {
    $sp = Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "$($cfg.SmokeCmd) > `"$smokeF`" 2>&1" -WorkingDirectory $P -WindowStyle Hidden -PassThru
    if (-not $sp.WaitForExit([int]$cfg.SmokeTimeoutMinutes * 60 * 1000)) { Stop-Tree $sp.Id; $smokeOk = $false }
    elseif ($sp.ExitCode -ne 0) { $smokeOk = $false }
  }
  if ($smokeOk) {
    & git tag -f last-good 2>$null | Out-Null
    Remove-Item $failF -Force -ErrorAction SilentlyContinue
    Add-LoopEvent $P "smoke PASSED, tagged last-good"
  } elseif ((Test-Path $pauseF) -or (Test-Path $stopF)) {
    New-Item -ItemType File -Force -Path $intF | Out-Null
    Add-LoopEvent $P "smoke interrupted by pause/stop, not reverting"
    continue
  } else {
    $tail = if (Test-Path $smokeF) { (Get-Content $smokeF -Tail 80) -join "`n" } else { "" }
    Write-Utf8 $failF "Iteration $i was reverted because the smoke gate failed. Output:`n$tail"
    & git reset -q --hard last-good 2>$null | Out-Null
    & git clean -qfd 2>$null | Out-Null
    Add-LoopEvent $P "smoke FAILED, reverted to last-good"
  }
  Start-Sleep ([int]$cfg.SleepBetween)
}
Add-LoopEvent $P "loop stopped"
Remove-Item (Join-Path $H "loop.pid") -Force -ErrorAction SilentlyContinue
