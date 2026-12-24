# Runs the complete gated build on a disposable copy of the repository whose manifest names the
# SDK headers installed on this host. It exercises the guard, the plugin, the COM harness and the
# WinUI app on machines without the reviewed SDK bytes. It is not a review of those headers, and the
# repository's own manifest is never changed.
[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Debug',
    # Optional patch to try on the copy, such as a proposal awaiting code-owner review.
    [string]$Patch
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$powershell = (Get-Process -Id $PID).Path
$copy = Join-Path ([IO.Path]::GetTempPath()) ('aedae-hosted-sdk-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$archive = "$copy.zip"
& git -C $root archive --format=zip --output=$archive HEAD
if ($LASTEXITCODE -ne 0) { throw 'git archive failed' }
Expand-Archive -LiteralPath $archive -DestinationPath $copy

$manifestPath = Join-Path $copy 'reports/webauthnplugin-abi-manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$include = Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10\Include\$($manifest.sdkVersion)\um"
$reviewed = $true
foreach ($header in @($manifest.headers.PSObject.Properties)) {
    $actual = (Get-FileHash -LiteralPath (Join-Path $include $header.Name) -Algorithm SHA256).Hash
    Write-Output "$($header.Name): reviewed=$($actual -eq $header.Value) host=$actual"
    if ($actual -ne $header.Value) { $reviewed = $false }
    $header.Value = $actual
}

# The unmodified repository must refuse a host whose headers were not reviewed.
$output = (& $powershell -NoProfile -File (Join-Path $root 'scripts/verify-webauthnplugin-contract.ps1') 2>&1 | Out-String)
$verified = $LASTEXITCODE -eq 0
if ($verified -ne $reviewed) { throw "Contract verifier result does not match the host headers: $output" }
if (-not $reviewed -and $output -notmatch 'hash\s+mismatch') { throw "Contract verifier failed for another reason: $output" }
Write-Output "PASS real contract gate $(if ($reviewed) { 'accepts reviewed' } else { 'refuses unreviewed' }) host headers"

if ($Patch) {
    $patchPath = (Resolve-Path -LiteralPath $Patch).Path
    Push-Location $copy
    try {
        & git init --quiet .
        & git apply --ignore-whitespace $patchPath
        if ($LASTEXITCODE -ne 0) { throw "Patch does not apply: $patchPath" }
    }
    finally { Pop-Location }
    Write-Output "Applied to the disposable copy only: $patchPath"
}
$manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath
& $powershell -NoProfile -File (Join-Path $copy 'scripts/build.ps1') -Configuration $Configuration
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $powershell -NoProfile -File (Join-Path $copy 'tests/contract-locked-propagation.ps1')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Output "PASS full $Configuration build on the disposable copy: $copy"
