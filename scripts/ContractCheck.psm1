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
    $targets = @()
    $srcRoot = Join-Path $Root 'src'
    if (-not (Test-Path -LiteralPath $srcRoot -PathType Container)) { throw "Source root is missing: $srcRoot" }
    $targets += Get-ChildItem -LiteralPath $srcRoot -Recurse -File -Force
    $targets += Get-ChildItem -Path (Join-Path $Root '*') -File -Force -Include '*.sln', '*.props', '*.targets', '*.rsp'
    foreach ($dir in @('build', 'tests')) {
        $path = Join-Path $Root $dir
        # Documentation and PowerShell are not compiled, and the guard tests must name what they reject.
        if (Test-Path $path) { $targets += Get-ChildItem -LiteralPath $path -Recurse -File -Force | Where-Object { $_.Extension -notin @('.md', '.ps1') } }
    }
    $path = Join-Path $Root 'artifacts'
    if (Test-Path $path) { $targets += Get-ChildItem $path -Recurse -File -Force -Include '*.map', '*.vcxproj', '*.props', '*.def' }
    foreach ($file in $targets) {
        if (Select-String -LiteralPath $file.FullName -Pattern 'EXPERIMENTAL_' -SimpleMatch -Quiet -ErrorAction Stop) {
            throw "Prohibited EXPERIMENTAL_ API reference (ADR-001) in: $($file.FullName)"
        }
        foreach ($token in @('WebAuthNPluginAddAuthenticator2', 'WebAuthNPluginPerformUserVerification2', 'WebAuthNPluginUpdateAuthenticatorDetails2', 'WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS_2', 'WEBAUTHN_PLUGIN_USER_VERIFICATION_REQUEST_2', 'WEBAUTHN_PLUGIN_UPDATE_AUTHENTICATOR_DETAILS_2')) {
            if (Select-String -LiteralPath $file.FullName -Pattern $token -SimpleMatch -Quiet -ErrorAction Stop) {
                throw "Prohibited WebAuthn plugin v2 API reference (ADR-001) in: $($file.FullName)"
            }
        }
        # ADR-002: SQLite is not an approved dependency. The amalgamation may still sit untracked
        # under external/, so a prose ban is not enough — fail the build on any reference to it.
        foreach ($token in @('sqlite3.h', 'sqlite3.c', 'sqlite3ext.h', 'sqlite-amalgamation')) {
            if (Select-String -LiteralPath $file.FullName -Pattern $token -SimpleMatch -Quiet -ErrorAction Stop) {
                throw "Prohibited SQLite dependency reference (ADR-002) in: $($file.FullName)"
            }
        }
    }
}
Export-ModuleMember -Function Invoke-AeDaeProjectSdkCheck, Invoke-AeDaeHeaderCheck, Invoke-AeDaeSourceCheck
