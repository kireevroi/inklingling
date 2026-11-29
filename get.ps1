# One-line installer / updater for Windows (PowerShell):
#   irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1 | iex
# With options:
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1))) -LlmLauncher 'C:\path\start.cmd'
param(
  [string]$LlmLauncher = "",
  [string]$Project = "",
  [string]$Distro = "",
  [switch]$SkipPolyStrata
)
$ErrorActionPreference = "Stop"
$repo = if ($env:INKLINGLING_REPO) { $env:INKLINGLING_REPO } else { "https://github.com/kireevroi/inklingling" }
$zip = Join-Path $env:TEMP "inklingling.zip"
$dir = Join-Path $env:TEMP "inklingling-src"
Write-Host "Downloading inklingling..."
Invoke-WebRequest "$repo/archive/refs/heads/main.zip" -OutFile $zip -UseBasicParsing
if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
Expand-Archive $zip -DestinationPath $dir
$src = (Get-ChildItem $dir -Directory | Select-Object -First 1).FullName
$args2 = @{}
if ($LlmLauncher) { $args2.LlmLauncher = $LlmLauncher }
if ($Project) { $args2.Project = $Project }
if ($Distro) { $args2.Distro = $Distro }
if ($SkipPolyStrata) { $args2.SkipPolyStrata = $true }
& (Join-Path $src "install.ps1") @args2
