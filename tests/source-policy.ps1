# Runs the parts of the contract guard that do not need the pinned SDK headers, so any host can
# check them. It does not replace scripts/verify-webauthnplugin-contract.ps1.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'scripts/ContractCheck.psm1') -Force
$manifest = Join-Path $root 'reports/webauthnplugin-abi-manifest.json'

function Assert-Rejected([string]$Name, [string]$ExpectedMessage, [scriptblock]$Action) {
    $message = $null
    try { & $Action } catch { $message = $_.Exception.Message }
    if ($null -eq $message) { throw "$Name was accepted" }
    if ($message -notlike $ExpectedMessage) { throw "$Name was rejected for the wrong reason: $message" }
    Write-Output "PASS $Name rejected"
}

$projects = @('AeDaePlugin', 'AeDaeApp', 'ComActivationHarness') | ForEach-Object { Join-Path $root "build/$_.vcxproj" }
Invoke-AeDaeProjectSdkCheck $projects $manifest
Write-Output 'PASS native projects name the reviewed SDK'
Invoke-AeDaeSourceCheck $root
Write-Output 'PASS repository sources contain no prohibited reference'

Assert-Rejected 'SDK version mismatch' 'Pinned build project targets*' {
    Invoke-AeDaeProjectSdkCheck @((Join-Path $root 'tests/fixtures/WindowsSdkVersionMismatch.vcxproj')) $manifest
}
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('aedae-source-policy-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $fixture 'src') | Out-Null
$file = Join-Path $fixture 'src/Fixture.cpp'
$lock = $null
try {
    Set-Content -LiteralPath $file -Value 'EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(nullptr, nullptr);'
    Assert-Rejected 'experimental API reference' 'Prohibited EXPERIMENTAL_ API reference*' { Invoke-AeDaeSourceCheck $fixture }
    Set-Content -LiteralPath $file -Value '#include "sqlite3.h"'
    Assert-Rejected 'SQLite reference' 'Prohibited SQLite dependency reference*' { Invoke-AeDaeSourceCheck $fixture }
    Set-Content -LiteralPath $file -Value '// clean'
    $lock = [IO.File]::Open($file, 'Open', 'Read', 'None')
    Assert-Rejected 'unreadable source' '*Fixture.cpp*' { Invoke-AeDaeSourceCheck $fixture }
}
finally {
    if ($lock) { $lock.Dispose() }
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
