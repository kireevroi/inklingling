<#
inklingling installer: full native Windows (no WSL).
Model server (PolyStrata) and agent loop both run on Windows. Claude Code uses Git Bash for its shell.

usage (PowerShell, in this folder):
  powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
options:
  -LlmLauncher 'C:\path\start.cmd'   your own script/bat that starts the model server (default: PolyStrata's START-HERE.bat)
  -Project 'C:\path\my-game'         project folder (default: current project, else %USERPROFILE%\my-project; an existing folder is adopted)
  -SkipPolyStrata                    don't download PolyStrata (you run some other server on 127.0.0.1:8080)
#>
param(
  [string]$LlmLauncher = "",
  [string]$Project = "",
  [switch]$SkipPolyStrata
)
$ErrorActionPreference = "Stop"
function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Fail($m) { Write-Host $m -ForegroundColor Red; exit 1 }
function Refresh-Path { $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User") }

Step "Tools (winget)"
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Fail "winget not found. Install 'App Installer' from the Microsoft Store, then run this again." }
$pkgs = @(
  @{ cmd = "git";    id = "Git.Git" },
  @{ cmd = "node";   id = "OpenJS.NodeJS.LTS" },
  @{ cmd = "jq";     id = "jqlang.jq" },
  @{ cmd = "magick"; id = "ImageMagick.ImageMagick" }
)
foreach ($p in $pkgs) {
  if (Get-Command $p.cmd -ErrorAction SilentlyContinue) { Write-Host "ok  $($p.cmd)"; continue }
  Write-Host "installing $($p.id)"
  winget install --id $p.id -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
  Refresh-Path
}
$gitBash = Join-Path $env:ProgramFiles "Git\bin"
if ((Test-Path $gitBash) -and ($env:Path -notlike "*$gitBash*")) {
  $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
  [Environment]::SetEnvironmentVariable("Path", "$userPath;$gitBash", "User"); Refresh-Path
}

Step "Claude Code"
if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
  Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression
  Refresh-Path
  $local = Join-Path $env:USERPROFILE ".local\bin"
  if ((Test-Path $local) -and ($env:Path -notlike "*$local*")) {
    [Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";$local", "User"); Refresh-Path
  }
}
if (Get-Command claude -ErrorAction SilentlyContinue) { & claude --version } else { Write-Host "Claude Code not on PATH yet; open a new terminal after install." -ForegroundColor Yellow }

Step "Search engine (SearXNG via Docker Desktop, optional)"
if (Get-Command docker -ErrorAction SilentlyContinue) {
  $sx = Join-Path $env:USERPROFILE "searxng"
  New-Item -ItemType Directory -Force -Path $sx | Out-Null
  $sf = Join-Path $sx "settings.yml"
  if (-not (Test-Path $sf)) {
    $key = -join ((1..64) | ForEach-Object { "{0:x}" -f (Get-Random -Maximum 16) })
    Set-Content -Path $sf -Encoding ASCII -Value "use_default_settings: true`nserver:`n  secret_key: `"$key`"`n  limiter: false`n  bind_address: `"0.0.0.0`"`nsearch:`n  formats:`n    - html`n    - json"
  }
  & docker rm -f searxng 2>$null | Out-Null
  & docker run -d --name searxng --restart unless-stopped -p 127.0.0.1:8888:8080 -v "${sx}:/etc/searxng" searxng/searxng | Out-Null
  if ($LASTEXITCODE -eq 0) { Write-Host "SearXNG on 127.0.0.1:8888" } else { Write-Host "Docker is installed but not running; start Docker Desktop and re-run to get search." -ForegroundColor Yellow }
} else {
  Write-Host "Docker Desktop not found: the agent won't be able to search the web. Install Docker Desktop and re-run this to add it." -ForegroundColor Yellow
}

Step "Model server"
$cfgDir = Join-Path $env:APPDATA "inklingling"; $cfgFile = Join-Path $cfgDir "config.json"
$firstInstall = -not (Test-Path $cfgFile)
if ($LlmLauncher) {
  if (-not (Test-Path $LlmLauncher)) { Fail "Launcher not found: $LlmLauncher" }
} elseif ($firstInstall) {
  $LlmLauncher = @(
    (Join-Path $env:USERPROFILE "Documents\PolyStrata\START-HERE.bat"),
    (Join-Path $env:USERPROFILE "PolyStrata\START-HERE.bat"),
    "C:\PolyStrata\START-HERE.bat"
  ) | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $LlmLauncher -and -not $SkipPolyStrata) {
    $dest = Join-Path $env:USERPROFILE "Documents\PolyStrata"
    Write-Host "Downloading PolyStrata to $dest"
    $zip = Join-Path $env:TEMP "polystrata.zip"
    Invoke-WebRequest "https://github.com/VecSzn/PolyStrata/archive/refs/heads/main.zip" -OutFile $zip -UseBasicParsing
    $tmp = Join-Path $env:TEMP "polystrata-extract"
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $zip -DestinationPath $tmp
    Move-Item (Get-ChildItem $tmp -Directory | Select-Object -First 1).FullName $dest
    Remove-Item $zip, $tmp -Recurse -Force -ErrorAction SilentlyContinue
    $LlmLauncher = Join-Path $dest "START-HERE.bat"
    Write-Host "Opening PolyStrata setup in a new window: pick a model, let it download, and leave the window open." -ForegroundColor Yellow
    Start-Process -FilePath $LlmLauncher -WorkingDirectory $dest
  }
}
if ($LlmLauncher) { Write-Host "Launcher: $LlmLauncher" }

Step "inklingling"
$app = Join-Path $env:LOCALAPPDATA "inklingling\app"
if ((Resolve-Path $PSScriptRoot).Path -ne $app) {
  if (Test-Path $app) { Remove-Item $app -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $app | Out-Null
  Get-ChildItem $PSScriptRoot -Force | Where-Object { $_.Name -ne ".git" } | Copy-Item -Destination $app -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
if ($firstInstall) {
  $cfg = [ordered]@{
    BaseUrl = "http://127.0.0.1:8080"; Model = ""; AuthToken = "local"
    ClaudeConfigDir = (Join-Path $env:USERPROFILE ".claude-local")
    LlmLauncher = "$LlmLauncher"
    UnloadUrl = "http://127.0.0.1:8080/unload"
    IterTimeoutMinutes = 120; CriticEvery = 5; ThinkingTokens = 16000; SleepBetween = 10
    SmokeCmd = "npm run smoke --if-present"; SmokeTimeoutMinutes = 10
    Sandbox = "keep"; SearxngPort = 8888; ProtectedPorts = "8080 8888"
  }
  $cfg | ConvertTo-Json | Set-Content -Path $cfgFile -Encoding UTF8
  Write-Host "Created $cfgFile"
} else {
  if ($LlmLauncher) { $c = Get-Content $cfgFile -Raw | ConvertFrom-Json; $c.LlmLauncher = $LlmLauncher; $c | ConvertTo-Json | Set-Content $cfgFile -Encoding UTF8 }
  Write-Host "Keeping existing $cfgFile"
}
$ccd = (Get-Content $cfgFile -Raw | ConvertFrom-Json).ClaudeConfigDir
New-Item -ItemType Directory -Force -Path $ccd | Out-Null

$shim = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\inklingling.cmd"
Set-Content -Path $shim -Encoding ASCII -Value "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$app\win\inklingling.ps1`" %*"
Write-Host "Command: inklingling ($shim)"

Step "Project"
$cli = Join-Path $app "win\inklingling.ps1"
$cur = Join-Path $cfgDir "current"
if (-not $Project) { $Project = if (Test-Path $cur) { (Get-Content $cur -Raw).Trim() } else { Join-Path $env:USERPROFILE "my-project" } }
if (Test-Path (Join-Path $Project ".harness")) { Set-Content -Path $cur -Value $Project; Write-Host "Project exists: $Project" }
elseif ((Test-Path $Project) -and (Get-ChildItem $Project -Force | Select-Object -First 1)) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cli adopt $Project }
else { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cli new $Project }

Step "Done"
Write-Host @"
Open a NEW terminal (so PATH updates apply), then:
  1. write your spec in the project's AGENTS.md (it's a template; 'inklingling path' shows where)
  inklingling doctor     check everything
  inklingling start      start model server + loop, show the live view (Ctrl-C closes the view only)
  inklingling pause      free the GPU, then: inklingling resume
  inklingling stop       stop everything
  inklingling help       all commands
"@
