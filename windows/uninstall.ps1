# Uninstall Kanmli (Windows preview).
#
# 1. As you: remove Kanmli from your keyboards (and Arabic (Saudi Arabia), if the installer added it
#    and nothing else is left in it).
# 2. As administrator (Windows asks): unregister the keyboard and delete %ProgramFiles%\Kanmli. Files
#    still loaded by open apps are deleted at the next restart.
#
# What Kanmli learned from you stays in %LOCALAPPDATA%\Kanmli unless you pass -Purge.
#   powershell -NoProfile -ExecutionPolicy Bypass -File uninstall.ps1 [-Purge] [-Quiet]
[CmdletBinding()]
param([switch]$Quiet, [switch]$FilesOnly, [switch]$Purge)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

function Remove-Files {
    if (-not (Test-Path -LiteralPath $InstallDir)) { return }
    foreach ($arch in 'x64', 'x86') {
        if (Test-Path -LiteralPath (Join-Path $InstallDir "$arch\Kanmli.dll")) {
            $code = Invoke-Regsvr32 $arch @('/u')
            if ($code -ne 0) { Write-Warning "regsvr32 /u returned $code for the $arch keyboard" }
        }
    }
    Get-ChildItem -LiteralPath $InstallDir -Recurse -File | ForEach-Object { Remove-OrLater $_.FullName }
    Get-ChildItem -LiteralPath $InstallDir -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending |
        ForEach-Object { Remove-FolderOrLater $_.FullName }
    Remove-FolderOrLater $InstallDir
    Write-Host "Unregistered and removed: $InstallDir"
}

if ($FilesOnly) {
    Remove-Files
    exit 0
}

Remove-KanmliKeyboard
if ($Purge) {
    Remove-Item -LiteralPath $UserDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Deleted what Kanmli learned: $UserDir"
}

if (Test-Admin) {
    Remove-Files
} else {
    Write-Host 'Windows will ask for permission to remove Kanmli from Program Files...'
    $p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-FilesOnly')
    if ($p.ExitCode -ne 0) { throw 'The removal as administrator did not finish.' }
}

Write-Host ''
Write-Host 'Kanmli is uninstalled.'
if (Test-Path -LiteralPath $InstallDir) {
    Write-Host 'Some of its files are still in use by open apps; Windows deletes them at the next restart.'
}
if (-not $Purge -and (Test-Path -LiteralPath $UserDir)) {
    Write-Host "What it learned from you is still in $UserDir (delete that folder to remove it)."
}
if (-not $Quiet) { Read-Host 'Press Enter to close' | Out-Null }
