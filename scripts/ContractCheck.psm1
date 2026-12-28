$ErrorActionPreference = 'Stop'

function Invoke-AeDaeProjectSdkCheck {
    param([string[]]$ProjectFiles, [string]$ManifestPath)
    $manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json
    foreach ($project in $ProjectFiles) {
        $xml = [xml](Get-Content -LiteralPath $project -Raw)
        $pins = @($xml.SelectNodes("//*[local-name()='WindowsTargetPlatformVersion']"))
        $conditional = @($xml.SelectNodes("//*[local-name()='WindowsTargetPlatformVersion']/ancestor-or-self::*[@Condition]"))
        if ($pins.Count -ne 1 -or $conditional.Count -ne 0 -or $pins[0].InnerText.Trim() -ne $manifest.sdkVersion) { throw "Pinned build project targets an unapproved Windows SDK: $project" }
        # The hashed headers must be the compiled headers: refuse other ways to redirect them.
        $redirects = @($xml.SelectNodes("//*[local-name()='WindowsSdkDir' or local-name()='WindowsSDKVersion' or local-name()='UniversalCRTSdkDir' or local-name()='IncludePath' or local-name()='ExternalIncludePath' or local-name()='AdditionalIncludeDirectories' or local-name()='AdditionalOptions']"))
        $imports = @($xml.SelectNodes("//*[local-name()='Import']") | Where-Object { $_.Project -notlike '$(VCTargetsPath)\Microsoft.Cpp.*' })
        if ($redirects.Count -ne 0 -or $imports.Count -ne 0) { throw "Pinned build project can redirect the reviewed SDK headers: $project" }
        # MSBuild imports these from any parent directory without an Import element.
        for ($dir = Split-Path (Resolve-Path -LiteralPath $project).Path -Parent; $dir; $dir = Split-Path $dir -Parent) {
            foreach ($name in @('Directory.Build.props', 'Directory.Build.targets')) {
                if (Test-Path -LiteralPath (Join-Path $dir $name)) { throw "Implicit MSBuild import can redirect the reviewed SDK headers: $(Join-Path $dir $name)" }
            }
        }
    }
}
function Invoke-AeDaeHeaderCheck {
    param([string]$IncludeRoot, [string]$ManifestPath)
    $manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json
    if ((@($manifest.headers.PSObject.Properties.Name | Sort-Object) -join ',') -ne 'pluginauthenticator.h,webauthn.h,webauthnplugin.h') { throw 'The manifest must pin exactly the three contract headers.' }
    foreach ($header in $manifest.headers.PSObject.Properties) { $path = Join-Path $IncludeRoot $header.Name; if (-not (Test-Path $path -PathType Leaf)) { throw "Required official contract header is missing: $path" }; $actual=(Get-FileHash $path -Algorithm SHA256).Hash; if($actual -ne $header.Value){throw "$($header.Name) hash mismatch. Expected $($header.Value), got $actual."} }
    $plugin=Get-Content (Join-Path $IncludeRoot 'webauthnplugin.h') -Raw; $auth=Get-Content (Join-Path $IncludeRoot 'pluginauthenticator.h') -Raw
    foreach($symbol in $manifest.forbiddenUnprefixedSymbols){if($plugin -match "(?<!EXPERIMENTAL_)$([regex]::Escape($symbol))\("){throw "SECURITY CONTRACT CHANGE: unprefixed experimental API detected, new review required: $symbol"}}
    foreach($symbol in @('WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS','WebAuthNPluginAddAuthenticator(','EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(','WebAuthNPluginPerformUserVerification(','EXPERIMENTAL_WebAuthNPluginPerformUserVerification2(')){if(-not $plugin.Contains($symbol)){throw "Missing required WebAuthn Plugin API symbol: $symbol"}}
    if(-not $auth.Contains('IPluginAuthenticator')){throw 'Missing IPluginAuthenticator token.'}; $iid='MIDL_INTERFACE("'+$manifest.stableInterface.iid+'")';$start=$auth.IndexOf($iid);if($start -lt 0){throw 'Unexpected IPluginAuthenticator IID declaration.'};$end=$auth.IndexOf('    };',$start);if($end -lt 0){throw 'Unexpected IPluginAuthenticator declaration terminator.'};$body=$auth.Substring($start,$end-$start);$last=-1;foreach($m in $manifest.stableInterface.methods){$p=$body.IndexOf("$m(");if($p -lt 0 -or $p -le $last){throw 'Unexpected IPluginAuthenticator operation method order.'};$last=$p}
}
function Invoke-AeDaeSourceCheck {
    # ADR-001: the v2 plugin APIs are prohibited, with or without the EXPERIMENTAL_ prefix. Newer SDKs and
    # Windows builds expose them unprefixed, so the names are listed here too. The header check proves the
    # SDK still prefixes them; this proves our own sources never reference one. See
    # reports/lifecycle-security-review.md F8 and tasks.md T-018 MED-05.
    param([string]$Root)
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'src') -PathType Container)) { throw "Source root is missing: $(Join-Path $Root 'src')" }
    # Everything is scanned except the paths below: documents, tests that must name what they reject,
    # and separate projects. Invoke-AeDaeBuiltFileCheck scans whatever the compiler opens, so a skipped
    # file cannot be compiled unnoticed.
    $skippedFolders = @('.git', '.vs', '.claude', '.t020-review', 'artifacts', 'obj', 'reports', 'web', 'experiments', 'external/Windows-classic-samples')
    $skippedFiles = @('scripts/ContractCheck.psm1', 'scripts/test-webauthnplugin-contract-guard.ps1', 'tests/source-policy.ps1', 'tests/integration/OperationLifecycleTestPlan.md', '.github/workflows/ci.yml')
    $base = (Resolve-Path -LiteralPath $Root).ProviderPath.TrimEnd('\', '/')
    $folders = [Collections.Generic.Stack[string]]::new()
    $folders.Push($base)
    while ($folders.Count) {
        foreach ($item in Get-ChildItem -LiteralPath $folders.Pop() -Force -ErrorAction Stop) {
            $relative = $item.FullName.Substring($base.Length + 1).Replace('\', '/')
            if ($item.PSIsContainer) { if ($relative -in $skippedFolders) { continue } }
            elseif ($relative -in $skippedFiles -or ($relative -like '*.md' -and $relative -notlike '*/*')) { continue }
            if ($item.LinkType -in @('SymbolicLink', 'Junction')) { throw "Links are not allowed in the source tree: $($item.FullName)" }
            if ($item.PSIsContainer) { $folders.Push($item.FullName) } else { Assert-AeDaeCleanFile $item.FullName }
        }
    }
    $artifacts = Join-Path $base 'artifacts'
    if (Test-Path -LiteralPath $artifacts) {
        Get-ChildItem -LiteralPath $artifacts -Recurse -File -Force -ErrorAction Stop |
            Where-Object { $_.Extension -in @('.map', '.vcxproj', '.props', '.def') } | ForEach-Object { Assert-AeDaeCleanFile $_.FullName }
    }
}
function Assert-AeDaeCleanFile {
    param([string]$Path)
    # Dropping NUL bytes finds an ASCII name in UTF-16 text too, with or without a byte-order mark.
    try { $text = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($Path)).Replace("`0", '') }
    catch { throw "Source could not be read: $Path ($($_.Exception.Message))" }
    $groups = [ordered]@{
        'EXPERIMENTAL_ API reference (ADR-001)' = @('EXPERIMENTAL_')
        'WebAuthn plugin v2 API reference (ADR-001)' = @('WebAuthNPluginAddAuthenticator2', 'WebAuthNPluginPerformUserVerification2', 'WebAuthNPluginUpdateAuthenticatorDetails2', 'WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS_2', 'WEBAUTHN_PLUGIN_USER_VERIFICATION_REQUEST_2', 'WEBAUTHN_PLUGIN_UPDATE_AUTHENTICATOR_DETAILS_2')
        # ADR-002: SQLite is not an approved dependency, so a prose ban is not enough.
        'SQLite dependency reference (ADR-002)' = @('sqlite3.h', 'sqlite3.c', 'sqlite3ext.h', 'sqlite-amalgamation')
    }
    foreach ($group in $groups.GetEnumerator()) {
        foreach ($token in $group.Value) {
            if ($text.IndexOf($token, [StringComparison]::OrdinalIgnoreCase) -ge 0) { throw "Prohibited $($group.Key) in: $Path" }
        }
    }
}
function Invoke-AeDaeIdentifierCheck {
    # The plugin's AAGUID and CLSID must be the ones in the manifest. Text matching cannot follow everything the
    # compiler does, so the manifest also pins this header by hash: any edit to it needs code-owner review.
    param([string]$Root, [string]$ManifestPath)
    $ids = (Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json).productIdentifiers
    $path = Join-Path $Root 'src\Common\Identifiers.h'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Product identifier file is missing: $path" }
    $text = [IO.File]::ReadAllText($path)
    if (($text -replace '(?m)^#(pragma once|include <guiddef\.h>)\r?$', '') -cmatch '#|%:|//|/\*|R"') { throw "Only plain definitions are allowed in: $path" }
    $hex = ([guid]$ids.clsid).ToString('N')
    $words = @("0x$($hex.Substring(0, 8))", "0x$($hex.Substring(8, 4))", "0x$($hex.Substring(12, 4))") -join '\s*,\s*'
    $bytes = @(for ($i = 16; $i -lt 32; $i += 2) { "0x$($hex.Substring($i, 2))" }) -join '\s*,\s*'
    $expected = [ordered]@{
        kAaguid = "\bwchar_t\s+kAaguid\s*\[\s*\]\s*=\s*L`"$([regex]::Escape(([guid]$ids.aaguid).ToString()))`"\s*;"
        kPluginClsid = "\bCLSID\s+kPluginClsid\s*=\s*\{\s*$words\s*,\s*\{\s*$bytes\s*\}\s*\}\s*;"
    }
    foreach ($name in $expected.Keys) {
        if ([regex]::Matches($text, $name).Count -ne 1 -or $text -cnotmatch $expected[$name]) { throw "$name differs from the reviewed manifest in: $path" }
    }
}
function Invoke-AeDaeBuildFileCheck {
    # The build definition decides which headers and sources are compiled. MSBuild has too many ways to
    # redirect them to list, so every build file is pinned and any other MSBuild input is refused. The header
    # with the product identifiers is pinned here too.
    param([string]$Root, [string]$ManifestPath)
    $pins = @((Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json).buildFiles.PSObject.Properties)
    if ($pins.Count -eq 0) { throw 'Build file pins are missing from the manifest.' }
    $base = (Resolve-Path -LiteralPath $Root).ProviderPath.TrimEnd('\', '/')
    foreach ($pin in $pins) {
        $path = Join-Path $base $pin.Name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Pinned build file is missing: $path" }
        # Hash with LF line endings so that every checkout gives the same value.
        $text = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($path)).Replace("`r`n", "`n")
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $actual = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::GetEncoding(28591).GetBytes($text))).Replace('-', '') } finally { $sha.Dispose() }
        if ($actual -ne $pin.Value) { throw "Pinned build file changed, code-owner review required: $path. Expected $($pin.Value), got $actual." }
    }
    foreach ($item in Get-ChildItem -LiteralPath (Join-Path $base 'build') -Recurse -Force -ErrorAction Stop) {
        $relative = $item.FullName.Substring($base.Length + 1).Replace('\', '/')
        if ($relative -notin $pins.Name) { throw "Unpinned file in the build folder: $($item.FullName)" }
    }
    # MSBuild and NuGet pick these up from the repository root or any parent without a reference.
    for ($dir = $base; $dir; $dir = Split-Path $dir -Parent) {
        foreach ($path in [IO.Directory]::GetFiles($dir, 'Directory.*')) {
            if ([IO.Path]::GetExtension($path) -in @('.props', '.targets', '.rsp')) { throw "Implicit or unpinned MSBuild input: $path" }
        }
        foreach ($path in [IO.Directory]::GetFiles($dir, 'nuget.config')) { throw "NuGet configuration can redirect the locked packages: $path" }
    }
    foreach ($path in [IO.Directory]::GetFiles($base)) {
        $extension = [IO.Path]::GetExtension($path)
        if ($extension -in @('.props', '.targets', '.rsp', '.user', '.vcxproj') -or ($extension -eq '.sln' -and [IO.Path]::GetFileName($path) -notin $pins.Name)) { throw "Implicit or unpinned MSBuild input: $path" }
    }
}
function Invoke-AeDaeRestoredFileCheck {
    # MSBuild imports any <project>.*.props or .targets it finds under obj/. scripts/build.ps1 deletes obj/
    # before the restore, so only the files that NuGet writes may be there before the build.
    param([string]$Root)
    $base = (Resolve-Path -LiteralPath $Root).ProviderPath.TrimEnd('\', '/')
    $folder = 'obj/AeDaeManagementApp'
    $allowed = @($folder) + @('project.assets.json', 'project.nuget.cache', 'AeDaeManagementApp.vcxproj.nuget.dgspec.json', 'AeDaeManagementApp.vcxproj.nuget.g.props', 'AeDaeManagementApp.vcxproj.nuget.g.targets' | ForEach-Object { "$folder/$_" })
    foreach ($item in Get-ChildItem -LiteralPath (Join-Path $base 'obj') -Recurse -Force -ErrorAction Stop) {
        if ($item.FullName.Substring($base.Length + 1).Replace('\', '/') -notin $allowed) { throw "Unexpected file in obj after the restore: $($item.FullName)" }
    }
}
function Invoke-AeDaeBuiltFileCheck {
    # The projects make the compiler write a JSON record of each source and every header it opened. Source
    # code can print to the build log but cannot change these records. Run this on a build that started
    # without obj/, so that every source was compiled and every record is new.
    param([string]$Root, [string]$IncludeRoot, [string]$ManifestPath, [string]$Configuration)
    $manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
    $base = (Resolve-Path -LiteralPath $Root).ProviderPath.TrimEnd('\', '/') + '\'
    $um = [IO.Path]::GetFullPath($IncludeRoot).TrimEnd('\') + '\'
    $include = (Split-Path $um.TrimEnd('\') -Parent) + '\'
    # build.ps1 extracted these again for this build, after checking them against the lock file.
    $packages = "${base}artifacts\nuget\packages\"
    # Windows reports these two folders, so neither another drive nor an environment variable can stand in.
    $programFiles = @('ProgramFiles', 'ProgramFilesX86' | ForEach-Object { [regex]::Escape([Environment]::GetFolderPath($_)) }) -join '|'
    $toolset = "^($programFiles)\\Microsoft Visual Studio\\2022\\[^\\]+\\VC\\Tools\\MSVC\\[^\\]+\\(include|atlmfc\\include)\\"
    $opened = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($project in $manifest.buildFiles.PSObject.Properties.Name -like 'build/*.vcxproj') {
        $folder = Join-Path $base "obj\$([IO.Path]::GetFileNameWithoutExtension($project))\$Configuration"
        $sources = @(([xml](Get-Content -LiteralPath (Join-Path $base $project) -Raw)).SelectNodes("//*[local-name()='ClCompile']/@Include") | ForEach-Object { [IO.Path]::GetFullPath((Join-Path $base "build\$($_.Value)")) })
        $expected = @($sources | ForEach-Object { Join-Path $folder "$([IO.Path]::GetFileName($_)).json" })
        foreach ($record in $expected) { if (-not (Test-Path -LiteralPath $record -PathType Leaf)) { throw "The compiler left no record of opened files: $record" } }
        foreach ($record in Get-ChildItem -LiteralPath $folder -Recurse -File -Force -Filter '*.json' -ErrorAction Stop) {
            $data = ([IO.File]::ReadAllText($record.FullName) | ConvertFrom-Json).Data
            $i = [array]::FindIndex([string[]]$expected, [Predicate[string]] { param($path) $path -eq $record.FullName })
            if ($i -ge 0) { if ($data.Source -ne $sources[$i]) { throw "The compiler record is for another source: $($record.FullName)" } }
            elseif (-not $data.Source -or -not [IO.Path]::GetFullPath($data.Source).StartsWith($packages, [StringComparison]::OrdinalIgnoreCase)) { throw "The compiler recorded a source that the project does not list: $($record.FullName)" }
            if ($data.ProvidedModule -or $data.PCH -or @($data.ImportedModules).Count -or @($data.ImportedHeaderUnits).Count) { throw "Modules and precompiled headers are not covered by this check: $($data.Source)" }
            foreach ($path in @($data.Source) + @($data.Includes)) { if ($path) { [void]$opened.Add([IO.Path]::GetFullPath($path)) } }
        }
    }
    $headers = $manifest.headers.PSObject.Properties.Name
    foreach ($header in $headers) {
        if (-not $opened.Contains($um + $header)) { throw "The compiler did not open the reviewed header: $um$header" }
    }
    foreach ($path in $opened) {
        $name = [IO.Path]::GetFileName($path)
        if ($name -in $headers -and $path -ne ($um + $name)) { throw "The compiler opened an unreviewed copy of ${name}: $path" }
        if ($path.StartsWith($include, [StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($path -match $toolset) { continue }
        if (-not $path.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { throw "The compiler opened a file outside the reviewed locations: $path" }
        if ($path.Substring($base.Length) -match '^(obj|artifacts)\\' -and -not $path.StartsWith($packages, [StringComparison]::OrdinalIgnoreCase) -and -not $path.StartsWith("${base}obj\AeDaeManagementApp\$Configuration\GeneratedProjection\", [StringComparison]::OrdinalIgnoreCase)) { throw "The compiler opened an unexpected generated file: $path" }
        Assert-AeDaeCleanFile $path
    }
    # A linked library is not in these records, but a prohibited name must be in a finished program to be used.
    $programs = @(Get-ChildItem -LiteralPath (Join-Path $base "artifacts\$Configuration") -Recurse -File -Force -ErrorAction Stop | Where-Object { $_.Extension -in @('.exe', '.dll') })
    if ($programs.Count -eq 0) { throw "No finished programs were found for $Configuration." }
    foreach ($program in $programs) { Assert-AeDaeCleanFile $program.FullName }
}
Export-ModuleMember -Function Invoke-AeDaeProjectSdkCheck, Invoke-AeDaeHeaderCheck, Invoke-AeDaeSourceCheck, Invoke-AeDaeIdentifierCheck, Invoke-AeDaeBuildFileCheck, Invoke-AeDaeRestoredFileCheck, Invoke-AeDaeBuiltFileCheck
