# Install the preview zip the way a user does, check what Windows registered, then uninstall and check
# that nothing is left. Needs an administrator session (the GitHub Windows runner is one); changes
# this machine's keyboards, so run it only on a test machine.
#
#   powershell -File windows/test-install.ps1 -Zip dist\Kanmli-<version>-windows-preview.zip -Profiles <tsf_profiles.exe> [-Imm32 <imm32_harness.exe>]
#
# -Profiles: the tsf_profiles example (t3a-hotkey), which lists what TSF shows in the Win+Space list.
# -Imm32: upstream's IMM32 harness (t3a-tip), run while Kanmli is registered. It sends real keystrokes
# to a foreground window, which a CI session may not allow: its result is printed, not required.
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Zip, [string]$Profiles, [string]$Imm32)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
$script:failed = 0
function Check([bool]$ok, [string]$what, [string]$detail = '') {
    if ($ok) { Write-Host "PASS $what" } else { Write-Host "FAIL $what $detail"; $script:failed++ }
}
function Default-Value([string]$Key) {
    if (-not (Test-Path $Key)) { return $null }
    (Get-Item $Key).GetValue('')
}
function Tsf-Lines {
    if (-not $Profiles) { return @() }
    @(& $Profiles | Where-Object { $_ })
}

$work = Join-Path ([IO.Path]::GetTempPath()) "kanmli-install-test-$PID"
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
Expand-Archive -LiteralPath $Zip -DestinationPath $work
$dir = Join-Path $work 'Kanmli'
foreach ($f in $Payload + @('install.ps1', 'uninstall.ps1', 'common.ps1', 'Install Kanmli.cmd', 'Uninstall Kanmli.cmd', 'INSTALL.txt', 'Licenses\NOTICE.txt')) {
    Check (Test-Path -LiteralPath (Join-Path $dir $f)) "the zip holds $f"
}
$x64 = (Get-Item (Join-Path $dir 'x64\Kanmli.dll')).VersionInfo
Check ($x64.ProductName -eq 'Kanmli' -and $x64.CompanyName -eq 'Kanmli') 'the DLL says Kanmli (version info)' "$($x64.ProductName) / $($x64.CompanyName)"
Write-Host "  Kanmli.dll $($x64.ProductVersion), $([math]::Round((Get-Item (Join-Path $dir 'x64\Kanmli.dll')).Length / 1MB, 2)) MB"

Write-Host '== install'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'install.ps1') -Quiet
Check ($LASTEXITCODE -eq 0) 'install.ps1 finishes' "exit code $LASTEXITCODE"
foreach ($f in $Payload) { Check (Test-Path -LiteralPath (Join-Path $InstallDir $f)) "installed $f" }
$com64 = Default-Value "HKLM:\SOFTWARE\Classes\CLSID\$Clsid\InprocServer32"
$com32 = Default-Value "HKLM:\SOFTWARE\WOW6432Node\Classes\CLSID\$Clsid\InprocServer32"
Check ($com64 -ieq (Join-Path $InstallDir 'x64\Kanmli.dll')) 'COM: the 64-bit keyboard is registered' "$com64"
Check ($com32 -ieq (Join-Path $InstallDir 'x86\Kanmli.dll')) 'COM: the 32-bit keyboard is registered' "$com32"
$prof = "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$Clsid\LanguageProfile\0x00000401\$ProfileGuid"
Check (Test-Path $prof) 'TSF: one ar-SA language profile'
$langs = @(Get-ChildItem "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$Clsid\LanguageProfile" -ErrorAction SilentlyContinue)
Check ($langs.Count -eq 1) 'TSF: registered for ar-SA only' ($langs.PSChildName -join ',')
if (Test-Path $prof) {
    $desc = (Get-Item $prof).GetValue('Description')
    Check ($desc -eq 'Kanmli') 'TSF: the profile is named Kanmli' "$desc"
}
$keyboardCat = '{34745C63-B2F0-4784-8B67-5E12C8701A31}' # GUID_TFCAT_TIP_KEYBOARD
Check (Test-Path "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$Clsid\Category\Category\$keyboardCat\$Clsid") 'TSF: registered as a keyboard'
Check (-not (Test-Path 'HKLM:\SOFTWARE\Microsoft\CTF\TIP\{8A4B9277-1E2E-45E0-92A2-83FED833D8BF}')) 'no Type3arabi identity is registered'
$ar = Get-WinUserLanguageList | Where-Object { $_.LanguageTag -eq $Language } | Select-Object -First 1
Check ($ar -and ($ar.InputMethodTips | Where-Object { $_ -ieq $Tip })) 'Windows lists Kanmli among the Arabic keyboards (Get-WinUserLanguageList)' "$($ar.InputMethodTips -join ',')"
if ($Profiles) {
    $lines = Tsf-Lines
    $lines | ForEach-Object { Write-Host "  tsf: $_" }
    Check ([bool]($lines | Where-Object { $_ -eq "tip`tenabled`tKanmli" })) 'TSF enumerates Kanmli for ar-SA, enabled (what Win+Space lists)'
}

if ($Imm32) {
    Write-Host '== IMM32 harness (not required)'
    $log = Join-Path $work 'imm32.log'
    $p = Start-Process $Imm32 -NoNewWindow -PassThru -RedirectStandardOutput $log
    $null = $p.Handle # Windows PowerShell keeps the exit code only if the handle was opened
    $done = $p.WaitForExit(240000)
    if (-not $done) { $p.Kill() }
    Get-Content $log -Encoding UTF8 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  $_" }
    $code = if ($done) { $p.ExitCode } else { -1 }
    $what = switch ($code) { 0 { 'PASS' } 4 { 'SKIP' } -1 { 'TIMEOUT (stopped after 4 minutes)' } default { "FAIL (exit code $code)" } }
    Write-Host "$what imm32 harness: the keyboard in an IMM32 app, with real keystrokes"
}

# Which running processes loaded the installed keyboard (TSF loads it into apps once it is enabled).
$loaded = @(Get-Process | Where-Object {
    try { $_.Modules | Where-Object { $_.FileName -like "$InstallDir\*" } } catch { $null }
} | ForEach-Object { "$($_.ProcessName) ($($_.Id))" })
Write-Host "  processes with the installed Kanmli.dll loaded: $(if ($loaded) { $loaded -join ', ' } else { 'none' })"

Write-Host '== uninstall'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'uninstall.ps1') -Quiet -Purge
Check ($LASTEXITCODE -eq 0) 'uninstall.ps1 finishes' "exit code $LASTEXITCODE"
Check (-not (Test-Path "HKLM:\SOFTWARE\Classes\CLSID\$Clsid")) 'COM: the 64-bit registration is gone'
Check (-not (Test-Path "HKLM:\SOFTWARE\WOW6432Node\Classes\CLSID\$Clsid")) 'COM: the 32-bit registration is gone'
Check (-not (Test-Path "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$Clsid")) 'TSF: the profile is gone'
# Files that running apps still have loaded cannot be deleted now: uninstall.ps1 schedules them for
# deletion at the next restart (PendingFileRenameOperations, entries like "*1\??\C:\..."), as Windows
# installers do.
$pending = @((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction SilentlyContinue).PendingFileRenameOperations |
    Where-Object { $_ } | ForEach-Object { $_ -replace '^(\*\d+)?\\\?\?\\', '' })
$left = @(if (Test-Path -LiteralPath $InstallDir) { Get-ChildItem -LiteralPath $InstallDir -Recurse -File | ForEach-Object { $_.FullName } })
$notPending = @($left | Where-Object { $pending -notcontains $_ })
if ($left) { Write-Host "  still there, in use: $($left -join ', ')" }
$pending | Where-Object { $_ -like '*Kanmli*' } | ForEach-Object { Write-Host "  pending deletion at restart: $_" }
Check ((-not (Test-Path -LiteralPath $InstallDir)) -or ($notPending.Count -eq 0 -and $pending -contains $InstallDir)) 'the install folder is gone, or scheduled for deletion at the next restart' "not scheduled: $($notPending -join ', ')"
$ar = Get-WinUserLanguageList | Where-Object { $_.LanguageTag -eq $Language } | Select-Object -First 1
Check (-not ($ar -and ($ar.InputMethodTips | Where-Object { $_ -ieq $Tip }))) 'Kanmli is no longer among the keyboards'
if ($Profiles) {
    Check (-not (Tsf-Lines | Where-Object { $_ -like "*`tKanmli" })) 'TSF no longer lists Kanmli'
}

Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failed -gt 0) { throw "$script:failed check(s) failed" }
Write-Host 'all install checks passed'
