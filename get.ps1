# One-line installer / updater for Windows (PowerShell):
#   irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1 | iex
# With options:
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1))) -Mode hybrid -LlmLauncher 'C:\path\start.cmd'
#
# Modes:
#   hybrid   model server on Windows, agent loop in WSL (Linux tools, tmux view)
#   windows  everything native on Windows, no WSL
param(
  [ValidateSet("", "hybrid", "windows")][string]$Mode = "",
  [string]$LlmLauncher = "",
  [string]$Project = "",
  [string]$Distro = "",
  [switch]$SkipPolyStrata
)
$ErrorActionPreference = "Stop"
if (-not $Mode) {
  Write-Host "How should inklingling run?"
  Write-Host "  1) hybrid   model on Windows, agent loop in WSL (recommended if you have WSL)"
  Write-Host "  2) windows  everything native on Windows, no WSL"
  $a = Read-Host "Choose 1 or 2"
  $Mode = if ($a -eq "2") { "windows" } else { "hybrid" }
}
$repo = if ($env:INKLINGLING_REPO) { $env:INKLINGLING_REPO } else { "https://github.com/kireevroi/inklingling" }
$zip = Join-Path $env:TEMP "inklingling.zip"
$dir = Join-Path $env:TEMP "inklingling-src"
Write-Host "Downloading inklingling ($Mode)..."
Invoke-WebRequest "$repo/archive/refs/heads/main.zip" -OutFile $zip -UseBasicParsing
if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
Expand-Archive $zip -DestinationPath $dir
$src = (Get-ChildItem $dir -Directory | Select-Object -First 1).FullName
$opts = @{}
if ($LlmLauncher) { $opts.LlmLauncher = $LlmLauncher }
if ($Project) { $opts.Project = $Project }
if ($SkipPolyStrata) { $opts.SkipPolyStrata = $true }
if ($Mode -eq "hybrid") {
  if ($Distro) { $opts.Distro = $Distro }
  & (Join-Path $src "install-hybrid.ps1") @opts
} else {
  & (Join-Path $src "install-windows.ps1") @opts
}
