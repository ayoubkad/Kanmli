# Build the Windows preview zip from built keyboard DLLs (used by .github/workflows/windows.yml).
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File windows/package.ps1 -Target <cargo target dir> [-Out dist]
#
# Needs: <target>\x86_64-pc-windows-msvc\release\t3a_tip.dll and <target>\i686-pc-windows-msvc\release\t3a_tip.dll
# (cargo build -p t3a-tip --release in vendor/type3arabi-1.1.5), and models\type3arabi.dat
# (scripts/fetch-model.sh). Output: <Out>\Kanmli-<version>-windows-preview.zip, holding a Kanmli folder.
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Target, [string]$Out = 'dist')
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$plist = Get-Content (Join-Path $Root 'app\Info.plist') -Raw
$Version = [regex]::Match($plist, '<key>CFBundleShortVersionString</key>\s*<string>([^<]+)</string>').Groups[1].Value
if (-not $Version) { throw 'no version in app/Info.plist' }

$Stage = Join-Path $Root 'build\windows-stage'
$Dir = Join-Path $Stage 'Kanmli'
Remove-Item $Stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path (Join-Path $Dir 'x64'), (Join-Path $Dir 'x86'), (Join-Path $Dir 'Licenses') | Out-Null

Copy-Item (Join-Path $Target 'x86_64-pc-windows-msvc\release\t3a_tip.dll') (Join-Path $Dir 'x64\Kanmli.dll')
Copy-Item (Join-Path $Target 'i686-pc-windows-msvc\release\t3a_tip.dll') (Join-Path $Dir 'x86\Kanmli.dll')
Copy-Item (Join-Path $Root 'models\type3arabi.dat') $Dir
Copy-Item (Join-Path $Root 'data\default-words.tsv') $Dir
foreach ($f in 'install.ps1', 'uninstall.ps1', 'common.ps1', 'Install Kanmli.cmd', 'Uninstall Kanmli.cmd', 'INSTALL.txt') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) $Dir
}
$Up = Join-Path $Root 'vendor\type3arabi-1.1.5'
Copy-Item (Join-Path $Root 'LICENSE') (Join-Path $Dir 'Licenses\LICENSE-Apache-2.0.txt')
Copy-Item (Join-Path $Root 'NOTICE') (Join-Path $Dir 'Licenses\NOTICE.txt')
foreach ($f in 'NOTICE.md', 'COPYRIGHT.md', 'DATASETS.md') {
    Copy-Item (Join-Path $Up $f) (Join-Path $Dir "Licenses\type3arabi-$f")
}
Copy-Item (Join-Path $Root 'vendor\patches\kanmli-engine.patch') (Join-Path $Dir 'Licenses\type3arabi-changes-by-kanmli.patch')

# The model's checksum, as scripts/fetch-model.sh checks it.
$sha = (Get-FileHash (Join-Path $Dir 'type3arabi.dat') -Algorithm SHA256).Hash.ToLower()
if ($sha -ne 'ee62d19aba4c64818ff0bbabcc7d2db9a3abcd8bb629da4fba5982de8a47a9bb') { throw "unexpected model ($sha)" }

New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Zip = Join-Path (Resolve-Path $Out) "Kanmli-$Version-windows-preview.zip"
Remove-Item $Zip -ErrorAction SilentlyContinue
Compress-Archive -Path $Dir -DestinationPath $Zip
Write-Host "packaged $Zip"
