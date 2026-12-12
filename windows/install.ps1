# Install Kanmli (Windows preview) for this user.
#
# 1. As administrator (Windows asks): copy Kanmli to %ProgramFiles%\Kanmli and register the keyboard
#    (regsvr32, 64-bit and 32-bit).
# 2. As you: add Kanmli to your Arabic keyboards (Arabic (Saudi Arabia) is added to your languages if
#    it is not there; nothing else in your language list changes).
#
# Run it from the unzipped Kanmli folder: double-click "Install Kanmli.cmd", or
#   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
# Options: -Quiet (no pause at the end), -FilesOnly (step 1 only; used by step 1 itself).
[CmdletBinding()]
param([switch]$Quiet, [switch]$FilesOnly)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

function Install-Files {
    $src = $PSScriptRoot
    foreach ($f in $Payload) {
        if (-not (Test-Path (Join-Path $src $f))) { throw "$f is missing next to install.ps1" }
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir 'x64'), (Join-Path $InstallDir 'x86') | Out-Null
    foreach ($f in $Payload) {
        $to = Join-Path $InstallDir $f
        # A keyboard DLL in use by running apps cannot be overwritten, but it can be renamed: the old
        # copy is deleted at the next restart, and apps load the new one when they start again.
        if ((Test-Path $to) -and $f -like '*.dll') { Move-Aside $to }
        Copy-Item (Join-Path $src $f) $to -Force
    }
    Get-ChildItem $InstallDir -Recurse -File | Unblock-File
    foreach ($arch in 'x64', 'x86') {
        $code = Invoke-Regsvr32 $arch @()
        if ($code -ne 0) { throw "regsvr32 failed for the $arch keyboard (exit code $code)" }
    }
    Write-Host "Installed and registered: $InstallDir"
}

if ($FilesOnly) {
    Install-Files
    exit 0
}

if (Test-Admin) {
    Install-Files
} else {
    Write-Host 'Windows will ask for permission to install Kanmli in Program Files...'
    $p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-FilesOnly')
    if ($p.ExitCode -ne 0) { throw 'The installation as administrator did not finish.' }
}

Add-KanmliKeyboard
Write-Host ''
Write-Host 'Kanmli is installed and added to your Arabic keyboards.'
Write-Host 'Switch to it with Win+Space (or the language button on the taskbar): "Arabic (Saudi Arabia) - Kanmli".'
Write-Host 'Apps that were already open may need to be restarted before Kanmli works in them.'
if (-not $Quiet) { Read-Host 'Press Enter to close' | Out-Null }
