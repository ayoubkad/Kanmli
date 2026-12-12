# Shared by install.ps1, uninstall.ps1 and test-install.ps1: Kanmli's identities and paths on Windows.

# The keyboard's own identities (vendor/type3arabi-1.1.5/crates/t3a-tip/src/ids.rs).
$Clsid = '{D0B0765D-B266-4F5C-BB23-2001E49483F7}'
$ProfileGuid = '{CDCE6BAA-CBE0-48A1-8E87-D977552F1E39}'
$Language = 'ar-SA'
$Tip = "0401:$Clsid$ProfileGuid"

$ProgramFiles64 = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$InstallDir = Join-Path $ProgramFiles64 'Kanmli'
$UserDir = Join-Path $env:LOCALAPPDATA 'Kanmli'
# Left by install.ps1 when it added Arabic (Saudi Arabia) to the languages, so uninstall.ps1 removes
# it again (only if Kanmli was its only keyboard).
$AddedMarker = Join-Path $UserDir 'installer-added-arabic.txt'
# What goes to the install folder (relative paths, the same in the zip).
$Payload = @('x64\Kanmli.dll', 'x86\Kanmli.dll', 'type3arabi.dat', 'default-words.tsv')

if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') {
    throw 'This preview of Kanmli is for Windows on Intel or AMD processors (x64). Windows on ARM is not supported yet.'
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# regsvr32 for the 64-bit (x64) or 32-bit (x86) keyboard DLL in the install folder. Returns its exit code.
function Invoke-Regsvr32([string]$Arch, [string[]]$Extra) {
    $folder = if ($Arch -eq 'x86') { 'SysWOW64' } else { 'System32' }
    $exe = Join-Path $env:SystemRoot "$folder\regsvr32.exe"
    $dll = Join-Path $InstallDir "$Arch\Kanmli.dll"
    $argList = @('/s') + $Extra + @("`"$dll`"")
    $p = Start-Process $exe -ArgumentList $argList -Wait -PassThru
    return $p.ExitCode
}

if (-not ('KanmliSetup.Native' -as [type])) {
    Add-Type -Namespace KanmliSetup -Name Native -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern bool MoveFileEx(string existing, string replacement, int flags);
'@
}

# Delete at the next restart (MoveFileEx with MOVEFILE_DELAY_UNTIL_REBOOT). [NullString]::Value:
# PowerShell would pass $null to a .NET string parameter as "", not NULL.
function Remove-AtRestart([string]$Path) {
    if ([KanmliSetup.Native]::MoveFileEx($Path, [NullString]::Value, 4)) {
        Write-Host "In use; deleted at the next restart: $Path"
    } else {
        $e = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        Write-Warning "Could not schedule $Path for deletion at the next restart (Windows error $e)"
    }
}

# Delete a file now, or at the next restart when running apps still have it loaded. (A delete can
# also succeed and leave the file in place until the app that holds it lets go: then too.)
function Remove-OrLater([string]$Path) {
    try { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop } catch { }
    if (Test-Path -LiteralPath $Path) { Remove-AtRestart $Path }
}

# Delete an empty folder now; a folder that still holds files in use, at the next restart (after them).
function Remove-FolderOrLater([string]$Path) {
    if (@(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue).Count -eq 0) {
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $Path) { Remove-AtRestart $Path }
}

# Rename a keyboard DLL that running apps may have loaded (allowed while in use), and delete the old
# copy at the next restart, so that a new one can be copied in its place.
function Move-Aside([string]$Path) {
    try { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop } catch { }
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $old = "$Path.old-" + [DateTime]::Now.ToString('yyyyMMddHHmmss')
    Rename-Item -LiteralPath $Path -NewName (Split-Path $old -Leaf) -Force
    Remove-AtRestart $old
}

# Add Kanmli to this user's Arabic (Saudi Arabia) keyboards.
function Add-KanmliKeyboard {
    $list = Get-WinUserLanguageList
    $lang = $list | Where-Object { $_.LanguageTag -eq $Language } | Select-Object -First 1
    if (-not $lang) {
        $list.Add($Language)
        $lang = $list | Where-Object { $_.LanguageTag -eq $Language } | Select-Object -First 1
        $lang.InputMethodTips.Clear()
        New-Item -ItemType Directory -Force -Path $UserDir | Out-Null
        Set-Content -LiteralPath $AddedMarker -Value 'The Kanmli installer added Arabic (Saudi Arabia) to the languages.'
    }
    if (-not ($lang.InputMethodTips | Where-Object { $_ -ieq $Tip })) {
        $lang.InputMethodTips.Add($Tip)
    }
    Set-WinUserLanguageList $list -Force
}

# Remove Kanmli from this user's keyboards (and Arabic (Saudi Arabia), if the installer added it and
# nothing else is left in it).
function Remove-KanmliKeyboard {
    $list = Get-WinUserLanguageList
    $changed = $false
    foreach ($lang in @($list)) {
        foreach ($t in @($lang.InputMethodTips | Where-Object { $_ -ieq $Tip })) {
            [void]$lang.InputMethodTips.Remove($t)
            $changed = $true
        }
    }
    $lang = $list | Where-Object { $_.LanguageTag -eq $Language } | Select-Object -First 1
    if ($lang -and $lang.InputMethodTips.Count -eq 0 -and (Test-Path -LiteralPath $AddedMarker) -and $list.Count -gt 1) {
        [void]$list.Remove($lang)
        $changed = $true
    }
    Remove-Item -LiteralPath $AddedMarker -ErrorAction SilentlyContinue
    if ($changed) { Set-WinUserLanguageList $list -Force }
}
