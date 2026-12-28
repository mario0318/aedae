[CmdletBinding()]
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug')
$ErrorActionPreference = 'Stop'

# Script success does not initialize LASTEXITCODE. Separate processes give each
# gate a fresh, explicit exit code instead of inheriting null or a stale failure.
$powershell = (Get-Process -Id $PID).Path
& $powershell -NoProfile -File (Join-Path $PSScriptRoot 'verify-webauthnplugin-contract.ps1')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $powershell -NoProfile -File (Join-Path $PSScriptRoot 'test-webauthnplugin-contract-guard.ps1')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$vswhere = 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path -LiteralPath $vswhere)) { throw 'Visual Studio Build Tools with C++ support is required.' }
# The projects pin the v143 toolset, so a newer Visual Studio must not be picked just for being latest.
$msbuild = & $vswhere -latest -products * -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
if (-not $msbuild) {
    # Build Tools can be complete on disk but missing from the installer's records.
    $buildTools = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools'
    $candidate = Join-Path $buildTools 'MSBuild\Current\Bin\MSBuild.exe'
    $toolset = Join-Path $buildTools 'MSBuild\Microsoft\VC\v170\Platforms\x64\PlatformToolsets\v143'
    if ((Test-Path -LiteralPath $candidate -PathType Leaf) -and (Test-Path -LiteralPath $toolset -PathType Container)) { $msbuild = $candidate }
}
if (-not $msbuild) { throw 'Visual Studio 2022 MSBuild with the v143 C++ toolset was not found.' }
# Start without old intermediate files or extracted packages: MSBuild would import or reuse whatever is
# there. A locked file stops the build here. The restore checks each package against the lock file.
foreach ($folder in @('obj', 'artifacts\nuget')) {
    $path = Join-Path (Split-Path $PSScriptRoot -Parent) $folder
    if ([IO.Directory]::Exists($path)) { [IO.Directory]::Delete($path, $true) }
}
# Restore only the project that has NuGet packages. Its project file pins the lock file, locked mode
# and package folder. A solution-wide restore could leak its state into the other native projects.
& $msbuild (Join-Path $PSScriptRoot '..\build\AeDaeManagementApp.vcxproj') '/t:Restore' "/p:Configuration=$Configuration" '/p:Platform=x64' '/nr:false'
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $powershell -NoProfile -File (Join-Path $PSScriptRoot 'verify-webauthnplugin-contract.ps1') -Restored
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $msbuild (Join-Path $PSScriptRoot '..\AeDae.sln') "/p:Configuration=$Configuration" '/p:Platform=x64' /m '/nr:false'
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $powershell -NoProfile -File (Join-Path $PSScriptRoot 'verify-webauthnplugin-contract.ps1') -Built $Configuration
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& (Join-Path $PSScriptRoot "..\artifacts\$Configuration\ComActivationHarness.exe") (Join-Path $PSScriptRoot "..\artifacts\$Configuration\aeDaePlugin.dll")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& (Join-Path $PSScriptRoot "..\artifacts\$Configuration\VaultStoreTests.exe")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& (Join-Path $PSScriptRoot "..\artifacts\$Configuration\ManagementModelTests.exe")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& (Join-Path $PSScriptRoot "..\artifacts\$Configuration\KeyProtectionTests.exe")
exit $LASTEXITCODE
