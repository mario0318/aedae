# Replaces the hosted runner's Windows SDK 10.0.26100.0 files with Microsoft's build 7705, the build the
# contract was reviewed against. It overwrites files under Program Files, so it refuses to run anywhere
# except a disposable GitHub-hosted runner. scripts/build.ps1 still verifies the header hashes afterwards.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'install-pinned-sdk.ps1 replaces system SDK files and runs only on a GitHub-hosted runner.'
}

# The package ships contract metadata flat. An installed SDK keeps it in <contract>\<version> folders, which
# is where cppwinrt looks, so rebuild that layout from the versions in the SDK's own manifests.
function Expand-ContractLayout([string]$References, [string[]]$Manifests) {
    foreach ($manifest in $Manifests) {
        foreach ($contract in ([xml](Get-Content -LiteralPath $manifest -Raw)).SelectNodes('//*[local-name()="ApiContract"]')) {
            $name = $contract.GetAttribute('name')
            $source = Join-Path $References "$name.winmd"
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "The package has no metadata for $name." }
            $target = Join-Path $References "$name\$($contract.GetAttribute('version'))"
            New-Item -ItemType Directory -Path $target -Force | Out-Null
            Move-Item -LiteralPath $source -Destination $target
        }
    }
    $left = @(Get-ChildItem -LiteralPath $References -Filter *.winmd -File)
    if ($left.Count) { throw "No contract version for: $($left.Name -join ', ')" }
}

$build = '10.0.26100.7705'
$sdk = '10.0.26100.0'
$kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10'
# SHA-512 values are the ones nuget.org publishes for these exact versions.
$packages = @(
    @{
        Id = 'microsoft.windows.sdk.cpp'
        Version = $build
        Sha512 = 'A0nPv2lksYw7XoEWj5ACHaAsN0hs0/ltDRWkGh1hFV7F5jk8wN2GbQKfuULgoeoFaX6IT12BiMw8q9kmCZrEZw=='
        Folders = [ordered]@{
            "c\Include\$sdk" = "Include\$sdk"
            "c\References\$sdk" = "References\$sdk"
            "c\UnionMetadata\$sdk" = "UnionMetadata\$sdk"
            "c\Platforms\UAP\$sdk" = "Platforms\UAP\$sdk"
            "c\Extension SDKs\WindowsDesktop\$sdk" = "Extension SDKs\WindowsDesktop\$sdk"
        }
        # This package has no cppwinrt.exe, so its tools are copied over the image's instead of replacing them.
        Overlay = @{ "c\bin\$sdk\x64" = "bin\$sdk\x64" }
    },
    @{
        Id = 'microsoft.windows.sdk.cpp.x64'
        Version = $build
        Sha512 = 'kAwZIjuwwHNAIrY7Vo2b3tl/59kGVyEUVJ94gq4nvIfeWdW66h33iA3blBSKxZUEx9dOS4HM6H+zYXV1ZCHz2w=='
        Folders = [ordered]@{
            'c\um\x64' = "Lib\$sdk\um\x64"
            'c\ucrt\x64' = "Lib\$sdk\ucrt\x64"
        }
        Overlay = @{}
    },
    @{
        # The C++/WinRT version the 7705 headers were generated with. Headers from another version don't compile with them.
        Id = 'microsoft.windows.cppwinrt'
        Version = '2.0.250303.1'
        Sha512 = 'rfnscFmliz4OsAV95SkAaS9YMFrui6cI0mXSc6gRJ5eL65vyWZsAhVthtyXU5usGIGtmiX6urvGuyDlI1gvCkw=='
        Folders = [ordered]@{}
        Overlay = @{ 'bin' = "bin\$sdk\x64" }
    }
)

$work = Join-Path $env:RUNNER_TEMP 'pinned-sdk'
New-Item -ItemType Directory -Path $work | Out-Null
$ProgressPreference = 'SilentlyContinue'
# Check every package before changing anything on the machine.
foreach ($package in $packages) {
    $file = Join-Path $work "$($package.Id).nupkg"
    $uri = "https://api.nuget.org/v3-flatcontainer/$($package.Id)/$($package.Version)/$($package.Id).$($package.Version).nupkg"
    Invoke-WebRequest -Uri $uri -OutFile $file -MaximumRetryCount 3 -RetryIntervalSec 5
    $actual = [Convert]::ToBase64String([Convert]::FromHexString((Get-FileHash -LiteralPath $file -Algorithm SHA512).Hash))
    if ($actual -cne $package.Sha512) { throw "$($package.Id) $($package.Version) hash mismatch: $actual" }
    $package.Root = Join-Path $work $package.Id
    [IO.Compression.ZipFile]::ExtractToDirectory($file, $package.Root)
    foreach ($source in @($package.Folders.Keys) + @($package.Overlay.Keys)) {
        if (-not (Test-Path -LiteralPath (Join-Path $package.Root $source) -PathType Container)) { throw "$($package.Id) has no $source folder" }
    }
    Write-Output "Verified $($package.Id) $($package.Version)"
}
$content = Join-Path $packages[0].Root 'c'
Expand-ContractLayout (Join-Path $content "References\$sdk") @(
    (Join-Path $content "Platforms\UAP\$sdk\Platform.xml"),
    (Join-Path $content "Extension SDKs\WindowsDesktop\$sdk\SDKManifest.xml"))
foreach ($package in $packages) {
    foreach ($folder in $package.Folders.GetEnumerator()) {
        $target = Join-Path $kits $folder.Value
        if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
        New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $package.Root $folder.Key) -Destination $target -Recurse
        Write-Output "Replaced $($folder.Value)"
    }
    foreach ($folder in $package.Overlay.GetEnumerator()) {
        $target = Join-Path $kits $folder.Value
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        Copy-Item -Path (Join-Path $package.Root "$($folder.Key)\*") -Destination $target -Recurse -Force
        Write-Output "Updated $($folder.Value)"
    }
}
