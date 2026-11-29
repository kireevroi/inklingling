<#
inklingling installer for Windows.
The model server (PolyStrata) runs natively on Windows; the agent loop runs in WSL.
After install, `inklingling start|stop|pause|resume|status|...` works from any PowerShell, cmd or WSL terminal.

usage (PowerShell, in this folder):
  powershell -ExecutionPolicy Bypass -File .\install-hybrid.ps1
options:
  -LlmLauncher 'C:\path\start.cmd'   your own script/bat that starts the model server (default: PolyStrata's START-HERE.bat)
  -Project '~/my-game'               project folder inside WSL (default: current project, else ~/my-project; an existing folder is adopted, not wiped)
  -Distro 'Ubuntu'                   which WSL distro to use (default: your default distro, never docker-desktop)
  -SkipPolyStrata                    don't download PolyStrata (you run some other server on 127.0.0.1:8080)
#>
param(
  [string]$LlmLauncher = "",
  [string]$Project = "",
  [string]$Distro = "",
  [switch]$SkipPolyStrata
)
$ErrorActionPreference = "Stop"
function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Fail($m) { Write-Host $m -ForegroundColor Red; exit 1 }

Step "Checks"
$build = [int](Get-CimInstance Win32_OperatingSystem).BuildNumber
if ($build -lt 22621) { Write-Host "Windows build ${build}: mirrored WSL networking needs Windows 11 22H2+ (build 22621). WSL may not reach the model server." -ForegroundColor Yellow }
if (-not (Get-Command nvidia-smi -ErrorAction SilentlyContinue)) { Write-Host "nvidia-smi not found: PolyStrata needs an NVIDIA GPU and driver 580+." -ForegroundColor Yellow }

Step "WSL"
$all = @((wsl.exe -l -q 2>$null) -replace "`0", "" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^docker-desktop' })
if (-not $all) {
  Write-Host "No Linux distro in WSL. Installing Ubuntu: reboot if asked, open Ubuntu once to create your user, then run this script again." -ForegroundColor Yellow
  wsl.exe --install -d Ubuntu
  exit 0
}
if (-not $Distro) {
  $default = ((wsl.exe -l -v 2>$null) -replace "`0", "" | Where-Object { $_ -match '^\s*\*' } | ForEach-Object { ($_ -replace '^\s*\*\s*', '' -split '\s+')[0] }) | Select-Object -First 1
  $Distro = if ($default -and $default -notmatch '^docker-desktop') { $default } else { $all[0] }
}
if ($all -notcontains $Distro) { Fail "WSL distro '$Distro' not found. Available: $($all -join ', ')" }
$wslUser = (wsl.exe -d $Distro -e whoami).Trim()
if ($wslUser -eq "root") { Fail "Default user in '$Distro' is root. Create a normal user (Claude Code refuses to skip permissions as root)." }
Write-Host "Using WSL distro '$Distro' as user '$wslUser'"

Step "WSL networking (so Linux reaches the model server on 127.0.0.1)"
$wslcfg = Join-Path $env:USERPROFILE ".wslconfig"
$cfgText = if (Test-Path $wslcfg) { Get-Content $wslcfg -Raw } else { "" }
if ($cfgText -notmatch "networkingMode\s*=\s*mirrored") {
  if ($cfgText -match "\[wsl2\]") { $cfgText = $cfgText -replace "\[wsl2\]", "[wsl2]`r`nnetworkingMode=mirrored" }
  else { $cfgText = $cfgText.TrimEnd() + "`r`n[wsl2]`r`nnetworkingMode=mirrored`r`n" }
  Set-Content -Path $wslcfg -Value $cfgText -Encoding ASCII
  Write-Host "Set networkingMode=mirrored in $wslcfg. It takes effect after 'wsl --shutdown', which closes all WSL windows." -ForegroundColor Yellow
  if ((Read-Host "Run 'wsl --shutdown' now? [y/N]") -eq "y") { wsl.exe --shutdown; Start-Sleep 3 }
} else { Write-Host "Already mirrored" }

Step "Model server"
if ($LlmLauncher) {
  if (-not (Test-Path $LlmLauncher)) { Fail "Launcher not found: $LlmLauncher" }
} else {
  $LlmLauncher = @(
    (Join-Path $env:USERPROFILE "Documents\PolyStrata\START-HERE.bat"),
    (Join-Path $env:USERPROFILE "PolyStrata\START-HERE.bat"),
    "C:\PolyStrata\START-HERE.bat"
  ) | Where-Object { Test-Path $_ } | Select-Object -First 1
}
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
if ($LlmLauncher) { Write-Host "Launcher: $LlmLauncher" } else { Write-Host "No launcher: start your model server yourself on 127.0.0.1:8080." }

Step "Agent loop in WSL (asks for your Linux sudo password)"
$src = (wsl.exe -d $Distro -e wslpath -a "$PSScriptRoot").Trim()
if (-not $src) { Fail "Could not map $PSScriptRoot into WSL." }
$launchArg = if ($LlmLauncher) { "--win-llm-launcher '$($LlmLauncher -replace "'", "'\''")'" } else { "--no-polystrata" }
$projArg = if ($Project) { "--project $Project" } else { "" }
$cmd = "set -e; rm -rf ~/.inklingling-app; cp -r '$src' ~/.inklingling-app; cd ~/.inklingling-app; sed -i 's/\r`$//' install.sh; bash install.sh $projArg $launchArg"
wsl.exe -d $Distro -e bash -lc $cmd
if ($LASTEXITCODE -ne 0) { Fail "WSL install failed, see above." }

Step "inklingling command for Windows"
$shim = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\inklingling.cmd"
Set-Content -Path $shim -Encoding ASCII -Value "@echo off`r`nwsl.exe -d $Distro -e /usr/local/bin/inklingling %*"
Write-Host "Created $shim"

Step "Done"
Write-Host @"
From any PowerShell / cmd / WSL terminal:
  1. write your spec in the project's AGENTS.md (it's a template; 'inklingling path' shows where)
  inklingling doctor     check everything
  inklingling start      start model server + loop, open the live view (detach: Ctrl-b d)
  inklingling pause      free the GPU, then: inklingling resume
  inklingling stop       stop everything
  inklingling help       all commands
"@
