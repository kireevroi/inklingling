# inklingling CLI for native Windows.
. (Join-Path $PSScriptRoot "common.ps1")
$cmd = if ($args.Count -gt 0) { $args[0] } else { "help" }
$rest = @(); if ($args.Count -gt 1) { $rest = $args[1..($args.Count - 1)] }
$cfg = Get-InkConfig
$Templates = Join-Path $script:AppDir "templates"
$CurrentF = Join-Path $script:CfgDir "current"

function Show-Usage {
  $cur = if (Test-Path $CurrentF) { (Get-Content $CurrentF -Raw).Trim() } else { "none" }
  Write-Host @"
inklingling: autonomous Claude Code loop on a local model (Windows)

  inklingling start            start model server + loop if needed, then show the live view
                               (Ctrl-C closes the view, the loop keeps running; --detach = no view)
  inklingling stop             stop everything now and unload the model (--soft = after current iteration)
  inklingling pause            stop the agent now, free the GPU; work is kept (--keep-model = don't unload)
  inklingling resume           continue after pause
  inklingling status           loop, iteration, gate results, inbox, model, GPU, recent events

  inklingling inbox "text"     ask it for something (handled next)
  inklingling inbox            open requests      (--done: finished ones)
  inklingling logs [N]         last N loop events
  inklingling view             live view

  inklingling reset            back up the project and start over (keeps spec, references, inbox)
  inklingling new <dir>        create a project [--spec FILE | --example pixel-roguelite]
  inklingling adopt <dir>      turn an existing folder/repo into a project (keeps history)
  inklingling use <dir>        switch the current project
  inklingling unload           unload the model from the GPU
  inklingling doctor           check the installation
  inklingling update           update to the latest version
  inklingling config           open the config

Current project: $cur   Config: $($script:CfgFile)
"@
}

function Get-Project {
  if ($env:INKLINGLING_PROJECT) { $p = $env:INKLINGLING_PROJECT }
  elseif (Test-Path (Join-Path (Get-Location) ".harness")) { $p = (Get-Location).Path }
  elseif (Test-Path $CurrentF) { $p = (Get-Content $CurrentF -Raw).Trim() }
  else { Write-Bad "No project. Run: inklingling new <dir>"; exit 1 }
  if (-not (Test-Path (Join-Path $p ".harness"))) { Write-Bad "$p is not an inklingling project"; exit 1 }
  return $p
}

function Write-HarnessMd($dir) {
  $t = Get-Content (Join-Path $Templates "HARNESS.md") -Raw
  $t = $t.Replace("{{SEARXNG_PORT}}", "$($cfg.SearxngPort)").Replace("{{PROTECTED_PORTS}}", "$($cfg.ProtectedPorts)").Replace("{{BASE_URL}}", "$($cfg.BaseUrl)")
  $t += "`n## Windows notes`n- This machine runs Windows. Your Bash tool runs in Git Bash: use forward slashes, and `npm`, `npx`, `node`, `git`, `curl`, `jq`, `magick` are on PATH.`n- To find what holds a port: ``netstat -ano | findstr :PORT``. Never kill processes on the protected ports.`n"
  Write-Utf8 (Join-Path $dir "HARNESS.md") $t
}

function Set-Trusted($dir) {
  # without this, Claude Code ignores the project's .claude/settings.json (incl. sandbox off)
  New-Item -ItemType Directory -Force -Path $cfg.ClaudeConfigDir | Out-Null
  $f = Join-Path $cfg.ClaudeConfigDir ".claude.json"
  $j = if ((Test-Path $f) -and (Get-Item $f).Length -gt 0) { Get-Content $f -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
  if (-not $j.PSObject.Properties["projects"]) { $j | Add-Member -NotePropertyName projects -NotePropertyValue ([pscustomobject]@{}) }
  foreach ($key in @($dir, ($dir -replace '\\', '/'))) {
    if (-not $j.projects.PSObject.Properties[$key]) { $j.projects | Add-Member -NotePropertyName $key -NotePropertyValue ([pscustomobject]@{}) }
    $j.projects.$key | Add-Member -Force -NotePropertyName hasTrustDialogAccepted -NotePropertyValue $true
  }
  Write-Utf8 $f ($j | ConvertTo-Json -Depth 20)
}

function Write-Scaffold($dir) {
  foreach ($d in ".harness\prompts", ".claude", "logs", "references") { New-Item -ItemType Directory -Force -Path (Join-Path $dir $d) | Out-Null }
  if (-not (Test-Path (Join-Path $dir ".harness\prompts\build.md"))) { Copy-Item (Join-Path $Templates "prompts\*.md") (Join-Path $dir ".harness\prompts\") }
  Write-HarnessMd $dir
  $claudeMd = Join-Path $dir "CLAUDE.md"
  if (Test-Path $claudeMd) { Remove-Item $claudeMd -Force }
  Write-Utf8 $claudeMd "@AGENTS.md`n@HARNESS.md`n"
  Set-Trusted $dir
  $sf = Join-Path $dir ".claude\settings.json"
  $tmpl = Get-Content (Join-Path $Templates "settings.json") -Raw | ConvertFrom-Json
  if (Test-Path $sf) {
    $s = Get-Content $sf -Raw | ConvertFrom-Json
    $s | Add-Member -Force -NotePropertyName permissions -NotePropertyValue $tmpl.permissions
  } else { $s = $tmpl }
  if ($cfg.Sandbox -eq "off") { $s | Add-Member -Force -NotePropertyName sandbox -NotePropertyValue ([pscustomobject]@{ enabled = $false }) }
  Write-Utf8 $sf ($s | ConvertTo-Json -Depth 10)
  $inbox = Join-Path $dir "INBOX.md"
  if (-not (Test-Path $inbox)) { Write-Utf8 $inbox "# Inbox`n`n## Open`n`n## Done`n" }
  $gi = Join-Path $dir ".gitignore"
  $have = if (Test-Path $gi) { Get-Content $gi } else { @() }
  foreach ($l in ".harness/", "logs/", "node_modules/", "dist/", "references/", "downloads/", "INBOX.md", "HARNESS.md") {
    if ($have -notcontains $l) { Add-Content -Path $gi -Value $l }
  }
}

function Test-Template($dir) {
  $f = Join-Path $dir "AGENTS.md"
  return (Test-Path $f) -and ((Get-Content $f -TotalCount 3) -join "`n") -match "INKLINGLING-TEMPLATE"
}

function Show-TemplateNote($dir) {
  Write-Host ""
  Write-Warn "========================================================================"
  Write-Warn " Next: write your spec in $dir\AGENTS.md"
  Write-Warn " It's a template right now; 'inklingling start' won't run until you edit it"
  Write-Warn " and delete its first line. Full example: inklingling new <dir> --example pixel-roguelite"
  Write-Warn "========================================================================"
}

function Set-Current($dir) { New-Item -ItemType Directory -Force -Path $script:CfgDir | Out-Null; Set-Content -Path $CurrentF -Value $dir }

function Invoke-New([string[]]$a) {
  $dir = $null; $spec = Join-Path $Templates "AGENTS.md"
  for ($k = 0; $k -lt $a.Count; $k++) {
    if ($a[$k] -eq "--spec") { $spec = $a[$k + 1]; $k++ }
    elseif ($a[$k] -eq "--example") { $spec = Join-Path $script:AppDir "examples\$($a[$k + 1])\AGENTS.md"; $k++ }
    else { $dir = $a[$k] }
  }
  if (-not $dir) { Write-Bad "usage: inklingling new <dir> [--spec FILE | --example pixel-roguelite]"; exit 1 }
  if (-not (Test-Path $spec)) { Write-Bad "spec not found: $spec"; exit 1 }
  if (Test-Path (Join-Path $dir ".harness")) { Write-Bad "$dir is already a project"; exit 1 }
  New-Item -ItemType Directory -Force -Path $dir | Out-Null; $dir = (Resolve-Path $dir).Path
  Copy-Item $spec (Join-Path $dir "AGENTS.md")
  Write-Scaffold $dir
  Push-Location $dir; & git init -q; Set-GitIdentity; & git add -A; & git commit -qm "init" | Out-Null; & git tag -f last-good | Out-Null; Pop-Location
  Set-Current $dir; Write-Ok "Project created: $dir (now current)"
  if (Test-Template $dir) { Show-TemplateNote $dir }
}

function Invoke-Adopt($dir) {
  if (-not $dir -or -not (Test-Path $dir)) { Write-Bad "usage: inklingling adopt <existing-dir>"; exit 1 }
  $dir = (Resolve-Path $dir).Path
  if (Test-Path (Join-Path $dir ".harness")) { Write-Bad "$dir is already a project"; exit 1 }
  $agents = Join-Path $dir "AGENTS.md"
  if (-not (Test-Path $agents) -or ((Get-Item $agents).Attributes -band [IO.FileAttributes]::ReparsePoint)) { Copy-Item (Join-Path $Templates "AGENTS.md") $agents -Force }
  Write-Scaffold $dir
  Push-Location $dir
  if (-not (Test-Path ".git")) { & git init -q }
  Set-GitIdentity
  foreach ($f in "INBOX.md", "HARNESS.md") { & git rm -q --cached $f 2>$null | Out-Null }
  & git add -A; & git commit -qm "adopt into inklingling" 2>$null | Out-Null; & git tag -f last-good | Out-Null
  Pop-Location
  Set-Current $dir; Write-Ok "Adopted $dir (now current). Its history and files are kept."
  if (Test-Template $dir) { Show-TemplateNote $dir }
}

function Start-Llm {
  if (Test-Server $cfg) { return $true }
  if (-not $cfg.LlmLauncher -or -not (Test-Path $cfg.LlmLauncher)) { Write-Bad "Model server not reachable at $($cfg.BaseUrl) and no LlmLauncher set in the config."; return $false }
  Write-Host -NoNewline "Starting model server"
  Start-Process -FilePath $cfg.LlmLauncher -WorkingDirectory (Split-Path $cfg.LlmLauncher)
  for ($k = 0; $k -lt 120; $k++) { if (Test-Server $cfg) { Write-Host ""; Write-Ok "Model server up at $($cfg.BaseUrl)"; return $true }; Write-Host -NoNewline "."; Start-Sleep 5 }
  Write-Host ""; Write-Bad "Model server not up after 10 min."; return $false
}

function Show-ModelWarning {
  if ($cfg.Model) { return }
  try { $d = (Invoke-RestMethod -Uri "$($cfg.BaseUrl)/v1/models" -TimeoutSec 5).data } catch { return }
  $real = @($d | Where-Object { -not $_.alias_of })
  if ($real.Count -gt 1) {
    Write-Warn "Model is empty but the server offers $($real.Count) models; the loop uses whichever is listed first."
    Write-Warn "Pin one in $($script:CfgFile), e.g. ""Model"": ""$($d[0].id)"""
  }
}

function Stop-Iteration($h) {
  $f = Join-Path $h "iter.pid"
  if (Test-Path $f) { Stop-Tree ([int](Get-Content $f -Raw).Trim()) }
}

function Stop-Strays($p) {
  # headless agents and loops started for this project (matched by the project path in their command line)
  Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine.Contains($p) -and ($_.CommandLine -match "loop\.ps1|claude(\.exe)?""?\s+-p|bypassPermissions") -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Tree $_.ProcessId }
}

function Set-GitIdentity {
  & git config user.email 2>$null | Out-Null; if ($LASTEXITCODE -ne 0) { & git config user.email "inklingling@localhost" }
  & git config user.name 2>$null | Out-Null; if ($LASTEXITCODE -ne 0) { & git config user.name "inklingling" }
}

switch ($cmd) {
  { $_ -in "start", "up", "run" } {
    $p = Get-Project; $h = Join-Path $p ".harness"
    if (Test-Template $p) { Write-Bad "$p\AGENTS.md is still the template. Write your spec there and delete its first line (INKLINGLING-TEMPLATE), then start again."; exit 1 }
    if (-not (Start-Llm)) { exit 1 }
    Show-ModelWarning
    Remove-Item (Join-Path $h "PAUSE") -Force -ErrorAction SilentlyContinue
    if (-not (Get-LoopPid $h)) {
      Remove-Item (Join-Path $h "STOP") -Force -ErrorAction SilentlyContinue
      Write-HarnessMd $p
      Set-Trusted $p
      $snap = Join-Path $h "run"; New-Item -ItemType Directory -Force -Path $snap | Out-Null
      Copy-Item (Join-Path $PSScriptRoot "*.ps1") $snap -Force
      Get-ChildItem (Join-Path $Templates "prompts\*.md") | ForEach-Object { $dst = Join-Path $h "prompts\$($_.Name)"; if (-not (Test-Path $dst)) { Copy-Item $_.FullName $dst } }
      Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$snap\loop.ps1`"", "-Project", "`"$p`"" -WindowStyle Minimized -WorkingDirectory $p | Out-Null
      Start-Sleep 2; Write-Ok "Started (minimized window 'inklingling loop')."
    } else { Write-Ok "Already running." }
    if ($rest -notcontains "--detach") { Write-Host "Live view (Ctrl-C closes the view, the loop keeps running):"; & (Join-Path $PSScriptRoot "watch.ps1") -Project $p }
  }
  { $_ -in "view", "watch", "attach" } { $p = Get-Project; & (Join-Path $PSScriptRoot "watch.ps1") -Project $p }
  "stop" {
    $p = Get-Project; $h = Join-Path $p ".harness"
    New-Item -ItemType File -Force -Path (Join-Path $h "STOP") | Out-Null
    Remove-Item (Join-Path $h "PAUSE") -Force -ErrorAction SilentlyContinue
    if ($rest -contains "--soft") { Write-Ok "Will stop after the current iteration."; break }
    Stop-Iteration $h
    $lp = Get-LoopPid $h; if ($lp) { Stop-Tree $lp }
    Stop-Strays $p
    Remove-Item (Join-Path $h "loop.pid"), (Join-Path $h "iter.pid") -Force -ErrorAction SilentlyContinue
    Write-Ok "Stopped."; Invoke-Unload $cfg; Show-Gpu
  }
  "pause" {
    $p = Get-Project; $h = Join-Path $p ".harness"
    if (-not (Get-LoopPid $h)) { Write-Bad "Not running."; exit 1 }
    New-Item -ItemType File -Force -Path (Join-Path $h "PAUSE") | Out-Null
    Stop-Iteration $h
    Write-Ok "Paused. Nothing calls the model until 'inklingling resume'; unfinished work is kept."
    if ($rest -notcontains "--keep-model") { Invoke-Unload $cfg }
    Show-Gpu
  }
  "resume" {
    $p = Get-Project; $h = Join-Path $p ".harness"
    Remove-Item (Join-Path $h "PAUSE") -Force -ErrorAction SilentlyContinue
    if (Get-LoopPid $h) { Write-Ok "Resumed; the model reloads on the first request." } else { Write-Warn "Loop isn't running. inklingling start" }
  }
  "inbox" {
    $p = Get-Project; $f = Join-Path $p "INBOX.md"
    if (-not (Test-Path $f)) { Write-Utf8 $f "# Inbox`n`n## Open`n`n## Done`n" }
    $lines = Get-Content $f
    if ($rest.Count -eq 0) {
      $on = $false; foreach ($l in $lines) { if ($l -match '^## Open') { $on = $true; continue }; if ($l -match '^## Done') { $on = $false }; if ($on -and $l.Trim()) { $l } }
    } elseif ($rest[0] -eq "--done") {
      $on = $false; foreach ($l in $lines) { if ($l -match '^## Done') { $on = $true }; if ($on) { $l } }
    } else {
      $item = "- [ ] $(Get-Date -Format 'yyyy-MM-dd HH:mm') $($rest -join ' ')"
      $out = New-Object System.Collections.Generic.List[string]; $done = $false
      foreach ($l in $lines) { $out.Add($l); if (-not $done -and $l -match '^## Open') { $out.Add($item); $done = $true } }
      Write-Utf8 $f (($out -join "`n") + "`n")
      Write-Ok "added: $item"
      Write-Host "Handled at the start of the next build iteration. Right now: inklingling pause --keep-model; inklingling resume" -ForegroundColor DarkGray
    }
  }
  "logs" {
    $p = Get-Project; $n = if ($rest.Count) { [int]$rest[0] } else { 30 }
    Get-Content (Join-Path $p "logs\all.jsonl") -ErrorAction SilentlyContinue | Where-Object { $_ -match '"type":\s*"loop"' } | Select-Object -Last $n | ForEach-Object { "  " + ($_ | ConvertFrom-Json).msg }
  }
  "status" {
    $p = Get-Project; $h = Join-Path $p ".harness"
    Write-Host "Project:  $p"
    $lp = Get-LoopPid $h
    if ($lp) { if (Test-Path (Join-Path $h "PAUSE")) { Write-Warn "Loop:     paused" } else { Write-Ok "Loop:     running (pid $lp)" } } else { Write-Host "Loop:     stopped" }
    $it = if (Test-Path (Join-Path $h "iteration")) { (Get-Content (Join-Path $h "iteration") -Raw).Trim() } else { 0 }
    Write-Host "Iteration: $it"
    $all = Join-Path $p "logs\all.jsonl"
    if (Test-Path $all) { $c = Get-Content $all; Write-Host "Gate:     $(($c | Select-String 'smoke PASSED').Count) passed, $(($c | Select-String 'smoke FAILED').Count) reverted" }
    $open = (Get-Content (Join-Path $p "INBOX.md") -ErrorAction SilentlyContinue | Where-Object { $_ -match '^- \[ \]' }).Count
    Write-Host "Inbox:    $open open"
    Push-Location $p; Write-Host "Commits:  $(& git rev-list --count HEAD 2>$null)"; Pop-Location
    Write-Host "Model:    $(Get-ModelList $cfg)"
    Show-Gpu
    Write-Host "Recent:"
    if (Test-Path $all) { Get-Content $all | Where-Object { $_ -match '"type":\s*"loop"' } | Select-Object -Last 8 | ForEach-Object { "  " + ($_ | ConvertFrom-Json).msg } }
  }
  "reset" {
    $p = Get-Project
    if ((Read-Host "Back up and reset $p? [y/N]") -ne "y") { break }
    & $PSCommandPath stop | Out-Null
    $bak = "$p-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Move-Item $p $bak
    New-Item -ItemType Directory -Force -Path (Join-Path $p ".harness") | Out-Null
    Copy-Item (Join-Path $bak "AGENTS.md") $p
    foreach ($x in "references", "INBOX.md") { if (Test-Path (Join-Path $bak $x)) { Copy-Item (Join-Path $bak $x) $p -Recurse } }
    if (Test-Path (Join-Path $bak ".harness\prompts")) { Copy-Item (Join-Path $bak ".harness\prompts") (Join-Path $p ".harness") -Recurse }
    Write-Scaffold $p
    Push-Location $p; & git init -q; Set-GitIdentity; & git add -A; & git commit -qm "init (reset)" | Out-Null; & git tag -f last-good | Out-Null; Pop-Location
    Write-Ok "Reset. Old project backed up to $bak. Start again: inklingling start"
  }
  { $_ -in "new", "init" } { Invoke-New $rest }
  "adopt" { Invoke-Adopt ($rest | Select-Object -First 1) }
  "use" {
    $d = $rest | Select-Object -First 1
    if (-not $d -or -not (Test-Path (Join-Path $d ".harness"))) { Write-Bad "not a project: $d"; exit 1 }
    Set-Current (Resolve-Path $d).Path; Write-Ok "current project: $((Resolve-Path $d).Path)"
  }
  "unload" { Invoke-Unload $cfg; Show-Gpu }
  "doctor" {
    $bad = $false
    foreach ($c in "git", "node", "npm", "claude", "jq", "magick", "curl") {
      if (Get-Command $c -ErrorAction SilentlyContinue) { Write-Ok "ok   $c" } else { Write-Warn "MISS $c"; $bad = $true }
    }
    if (Get-Command bash -ErrorAction SilentlyContinue) { Write-Ok "ok   git bash" } else { Write-Warn "MISS bash (Git for Windows): Claude Code needs it for its shell"; $bad = $true }
    if (Test-Server $cfg) { Write-Ok "ok   model server $($cfg.BaseUrl)" } else { Write-Warn "MISS model server $($cfg.BaseUrl) (inklingling start launches it)"; $bad = $true }
    try { Invoke-RestMethod "http://127.0.0.1:$($cfg.SearxngPort)/search?q=test&format=json" -TimeoutSec 5 | Out-Null; Write-Ok "ok   searxng :$($cfg.SearxngPort)" }
    catch { Write-Warn "NOTE searxng :$($cfg.SearxngPort) not running: the agent can't search the web (install Docker Desktop and re-run the installer)" }
    Show-ModelWarning
    if ($bad) { Write-Warn "Fix the MISS lines above." } else { Write-Ok "All good." }
  }
  "update" {
    $raw = if ($env:INKLINGLING_RAW) { $env:INKLINGLING_RAW } else { "https://raw.githubusercontent.com/kireevroi/inklingling/main" }
    & ([scriptblock]::Create((Invoke-RestMethod "$raw/get.ps1"))) -Mode windows
  }
  "config" { Start-Process notepad.exe $script:CfgFile }
  "path" { Get-Project }
  default { Show-Usage }
}
