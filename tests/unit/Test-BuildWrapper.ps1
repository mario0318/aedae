[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$powershell = (Get-Process -Id $PID).Path
$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('aedae-build-gates-' + [guid]::NewGuid().ToString('N'))
foreach ($failingGate in @('verify', 'negative')) {
    $scripts = Join-Path $fixtureRoot "$failingGate/scripts"
    New-Item -ItemType Directory -Path $scripts -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $repo 'scripts/build.ps1') -Destination $scripts
    $verify = if ($failingGate -eq 'verify') { 'gate-fail-23.ps1' } else { 'gate-success.ps1' }
    $negative = if ($failingGate -eq 'negative') { 'gate-fail-23.ps1' } else { 'gate-success.ps1' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "fixtures/$verify") -Destination (Join-Path $scripts 'verify-webauthnplugin-contract.ps1')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "fixtures/$negative") -Destination (Join-Path $scripts 'test-webauthnplugin-contract-guard.ps1')
    $output = & $powershell -NoProfile -File (Join-Path $scripts 'build.ps1') -Configuration Debug 2>&1
    if ($LASTEXITCODE -ne 23) { throw "Gate $failingGate failed to propagate exit 23: $LASTEXITCODE" }
    if ($output -match 'MSBuild|Build started') { throw "Gate $failingGate allowed compilation" }
    Write-Output "PASS $failingGate rejection stops build and preserves exit code"
}

# A stand-in MSBuild records its arguments, so restore order and failure handling are testable
# without Visual Studio. It does not prove that a real NuGet restore or C++ build succeeds.
foreach ($failingStep in @('restore', 'build')) {
    $root = Join-Path $fixtureRoot $failingStep
    $scripts = Join-Path $root 'scripts'
    New-Item -ItemType Directory -Path $scripts -Force | Out-Null
    foreach ($gate in @('verify-webauthnplugin-contract.ps1', 'test-webauthnplugin-contract-guard.ps1')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'fixtures/gate-success.ps1') -Destination (Join-Path $scripts $gate)
    }
    $calls = Join-Path $root 'calls.txt'
    $fakeMsbuild = Join-Path $root 'msbuild.cmd'
    $fakeVswhere = Join-Path $root 'vswhere.cmd'
    $exitRestore = if ($failingStep -eq 'restore') { 37 } else { 0 }
    Set-Content -LiteralPath $fakeVswhere -Value "@echo $fakeMsbuild"
    Set-Content -LiteralPath $fakeMsbuild -Value @(
        '@echo off', ">>`"$calls`" echo %*", "echo %* | findstr /C:`"/t:Restore`" >nul && exit /b $exitRestore", 'exit /b 38')
    $source = Get-Content -LiteralPath (Join-Path $repo 'scripts/build.ps1') -Raw
    $installed = 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not $source.Contains($installed)) { throw 'build.ps1 no longer uses the expected vswhere path; update this test' }
    Set-Content -LiteralPath (Join-Path $scripts 'build.ps1') -Value $source.Replace($installed, $fakeVswhere)
    & $powershell -NoProfile -File (Join-Path $scripts 'build.ps1') -Configuration Debug *> $null
    $expectedExit = if ($failingStep -eq 'restore') { 37 } else { 38 }
    if ($LASTEXITCODE -ne $expectedExit) { throw "$failingStep failure returned $LASTEXITCODE, expected $expectedExit" }
    $recorded = @(Get-Content -LiteralPath $calls)
    if ($recorded[0] -notmatch 'AeDaeManagementApp\.vcxproj.*/t:Restore') { throw "First MSBuild call was not the scoped restore: $($recorded[0])" }
    if ($failingStep -eq 'restore' -and $recorded.Count -ne 1) { throw 'A failed restore did not stop the build' }
    if ($failingStep -eq 'build' -and ($recorded.Count -ne 2 -or $recorded[1] -notmatch 'AeDae\.sln')) {
        throw 'The solution was not built once after the restore'
    }
    Write-Output "PASS $failingStep failure stops the wrapper and preserves exit code"
}
Write-Output "Synthetic build-gate fixtures retained at $fixtureRoot"
# Failures above throw. Without this, callers inherit the last simulated failure's exit code.
exit 0
