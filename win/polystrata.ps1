# PolyStrata + Inkling 2 Mini Prime setup for Windows. Dot-sourced by install-hybrid.ps1 and install-windows.ps1.
# Returns the launcher path (a .bat that starts PolyStrata with Prime), or "" if setup didn't finish.

$script:PolyRepoZip = "https://github.com/simplexai-labs/PolyStrata/archive/HEAD.zip"
$script:PrimeHF = "https://huggingface.co/nokeepai/Inkling-2-Mini-Prime-GGUF/resolve/main"
$script:PrimeFile = "Inkling-2-Mini-Prime-IQ3_M.gguf"
$script:MmprojFile = "mmproj-Inkling-2-Mini-Q8_0.gguf"

function Get-PrimeFiles($modelDir) {
  New-Item -ItemType Directory -Force -Path $modelDir | Out-Null
  foreach ($f in $script:PrimeFile, $script:MmprojFile) {
    $out = Join-Path $modelDir $f
    $minSize = if ($f -eq $script:MmprojFile) { 50MB } else { 10GB }
    if ((Test-Path $out) -and (Get-Item $out).Length -gt $minSize) { Write-Host "ok  $f already downloaded"; continue }
    Write-Host "downloading $f (Prime is ~13 GB; curl shows progress, and re-running resumes)"
    & curl.exe -L -C - --fail -o $out "$($script:PrimeHF)/$f"
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $f" }
  }
  return (Join-Path $modelDir $script:PrimeFile)
}

function Install-PolyStrataPrime {
  param([string]$PolyDir = (Join-Path $env:USERPROFILE "Documents\PolyStrata"),
        [string]$ModelDir = (Join-Path $env:USERPROFILE "Documents\LLM"))

  if (-not (Test-Path (Join-Path $PolyDir "START-HERE.bat"))) {
    Write-Host "Downloading PolyStrata to $PolyDir"
    $zip = Join-Path $env:TEMP "polystrata.zip"; $tmp = Join-Path $env:TEMP "polystrata-extract"
    Invoke-WebRequest $script:PolyRepoZip -OutFile $zip -UseBasicParsing
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $zip -DestinationPath $tmp
    New-Item -ItemType Directory -Force -Path (Split-Path $PolyDir) | Out-Null
    Move-Item (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName $PolyDir
    Remove-Item $zip, $tmp -Recurse -Force -ErrorAction SilentlyContinue
  }

  $gguf = Get-PrimeFiles $ModelDir

  $term = Join-Path $PolyDir "terminal"
  $cfgJson = Get-ChildItem $term -Filter "strata-*prime*.json" -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $cfgJson) {
    Write-Host ""
    Write-Host "PolyStrata setup for Prime will ask a few questions. Answer:" -ForegroundColor Yellow
    Write-Host "  Images: y    Context: 128K if your RAM allows (Claude Code compacts at 100K), else 64K    Conversation cache: y" -ForegroundColor Yellow
    Push-Location $PolyDir
    & cmd.exe /c "START-HERE.bat --custom-gguf `"$gguf`" --no-start"
    Pop-Location
    $cfgJson = Get-ChildItem $term -Filter "strata-*prime*.json" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cfgJson) { Write-Host "PolyStrata didn't create a Prime config. Run it yourself: cd $PolyDir; .\START-HERE.bat --custom-gguf `"$gguf`"" -ForegroundColor Red; return "" }
  }

  # Prime's recommended settings, a stable model name, and switch-by-name
  $c = Get-Content $cfgJson.FullName -Raw | ConvertFrom-Json
  $c | Add-Member -Force -NotePropertyName aliases -NotePropertyValue @("inkling-2-mini-prime")
  $c | Add-Member -Force -NotePropertyName switch_on_request -NotePropertyValue $true
  $c | Add-Member -Force -NotePropertyName sampling -NotePropertyValue ([pscustomobject]@{ temperature = 0.6; top_p = 1.0 })
  $c | Add-Member -Force -NotePropertyName reasoning_effort -NotePropertyValue 0.9
  $c | Add-Member -Force -NotePropertyName reasoning_budget_tokens -NotePropertyValue 4096
  [IO.File]::WriteAllText($cfgJson.FullName, ($c | ConvertTo-Json -Depth 20), (New-Object System.Text.UTF8Encoding $false))
  Write-Host "Configured $($cfgJson.Name): alias inkling-2-mini-prime, temp 0.6, effort 0.9, thinking budget 4096"

  $bat = Get-ChildItem $term -Filter "run-*prime*.bat" -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($bat) { return $bat.FullName }
  return (Join-Path $PolyDir "START-HERE.bat")
}
