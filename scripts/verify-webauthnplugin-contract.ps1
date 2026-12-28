[CmdletBinding()]
param([switch]$Restored, [ValidateSet('Debug', 'Release')][string]$Built)
$ErrorActionPreference = 'Stop'
$root=Split-Path $PSScriptRoot -Parent;$manifest=Join-Path $root 'reports\webauthnplugin-abi-manifest.json';Import-Module (Join-Path $PSScriptRoot 'ContractCheck.psm1') -Force
$projects=@((Join-Path $root 'build\AeDaePlugin.vcxproj'),(Join-Path $root 'build\AeDaeApp.vcxproj'),(Join-Path $root 'build\ComActivationHarness.vcxproj'));Invoke-AeDaeProjectSdkCheck $projects $manifest;Invoke-AeDaeBuildFileCheck $root $manifest
$sdk=(Get-Content $manifest -Raw|ConvertFrom-Json).sdkVersion;$include=Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10\Include\$sdk\um";Invoke-AeDaeHeaderCheck $include $manifest;Invoke-AeDaeSourceCheck $root;Invoke-AeDaeIdentifierCheck $root $manifest;if($Restored){Invoke-AeDaeRestoredFileCheck $root;Write-Output 'Restored files verified'};if($Built){Invoke-AeDaeBuiltFileCheck $root $include $manifest $Built;Write-Output "Compiled files and finished programs verified: $Built"};Write-Output "WebAuthn plugin contract verified: SDK $sdk"
