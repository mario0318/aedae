# T-014 contract guard: proposed fix for the human code owner

Date: 2026-12-24
Status: proposal only. No protected file was changed.
Covers: findings 1 to 3 in the 2026-12-24 T-014 section of `security-findings.md`, and T-018 MED-02.

## What the patch changes

- **SDK pin.** Parses each project as XML. It requires exactly one unconditional
  `WindowsTargetPlatformVersion`, and refuses header-path overrides, extra imports and
  `Directory.Build.props`/`.targets` files that MSBuild would import implicitly.
- **Source scan.** Covers hidden files, root-level MSBuild files, and every file in `build/` and
  `tests/` except Markdown and PowerShell, which are not compiled. It fails if `src/` is missing.
- **MED-02.** A v2 API that loses its `EXPERIMENTAL_` prefix now reports
  `SECURITY CONTRACT CHANGE` instead of a generic missing symbol.

It does not catch a prohibited name assembled by the preprocessor or from split strings (finding 4).

## Evidence

Run on PowerShell 7.4.6 on Linux, using a scratch copy of the module.

| Case | Current | Proposed |
| --- | --- | --- |
| Three real projects, and the repository scan | pass | pass |
| Wrong-SDK fixture | rejected | rejected |
| Second, conditional SDK version | **accepted** | rejected |
| Pin only in a comment, version from an import | **accepted** | rejected |
| `WindowsSdkDir` override | **accepted** | rejected |
| Extra `Import` | **accepted** | rejected |
| Parent `Directory.Build.props` | **accepted** | rejected |
| Prohibited name in `build/*.cpp`, `.h`, `.targets` | **accepted** | rejected |
| Prohibited name in `tests/*.cpp` or a hidden file | **accepted** | rejected |
| Stabilized v2 symbol | generic message | distinct message |
| Symbol missing entirely | generic message | generic message |

Not run: the full guard and `scripts/build.ps1` with this patch. Both need the pinned SDK headers.

## To apply

1. Save the diff below as a file and run `git apply` on it in a human-authored commit.
2. The diff also adds negative tests to `scripts/test-webauthnplugin-contract-guard.ps1`. They have
   been parsed but not run, because they need the pinned SDK headers.
3. On the machine with the pinned SDK, run `scripts/build.ps1` in Debug and Release, and
   `tests/contract-locked-propagation.ps1`.
4. Record the new hashes and approve the pull request as code owner.

```diff
--- a/scripts/ContractCheck.psm1
+++ b/scripts/ContractCheck.psm1
@@ -4,8 +4,20 @@
     param([string[]]$ProjectFiles, [string]$ManifestPath)
     $manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json
     foreach ($project in $ProjectFiles) {
-        $sdkMatches = [regex]::Matches((Get-Content $project -Raw), '<WindowsTargetPlatformVersion>(?<v>[^<]+)</WindowsTargetPlatformVersion>')
-        if ($sdkMatches.Count -ne 1 -or $sdkMatches[0].Groups['v'].Value.Trim() -ne $manifest.sdkVersion) { throw "Pinned build project targets an unapproved Windows SDK: $project" }
+        $xml = [xml](Get-Content -LiteralPath $project -Raw)
+        $pins = @($xml.SelectNodes("//*[local-name()='WindowsTargetPlatformVersion']"))
+        $conditional = @($xml.SelectNodes("//*[local-name()='WindowsTargetPlatformVersion']/ancestor-or-self::*[@Condition]"))
+        if ($pins.Count -ne 1 -or $conditional.Count -ne 0 -or $pins[0].InnerText.Trim() -ne $manifest.sdkVersion) { throw "Pinned build project targets an unapproved Windows SDK: $project" }
+        # The hashed headers must be the compiled headers: refuse other ways to redirect them.
+        $redirects = @($xml.SelectNodes("//*[local-name()='WindowsSdkDir' or local-name()='WindowsSDKVersion' or local-name()='UniversalCRTSdkDir' or local-name()='IncludePath' or local-name()='ExternalIncludePath' or local-name()='AdditionalIncludeDirectories' or local-name()='AdditionalOptions']"))
+        $imports = @($xml.SelectNodes("//*[local-name()='Import']") | Where-Object { $_.Project -notlike '$(VCTargetsPath)\Microsoft.Cpp.*' })
+        if ($redirects.Count -ne 0 -or $imports.Count -ne 0) { throw "Pinned build project can redirect the reviewed SDK headers: $project" }
+        # MSBuild imports these from any parent directory without an Import element.
+        for ($dir = Split-Path (Resolve-Path -LiteralPath $project).Path -Parent; $dir; $dir = Split-Path $dir -Parent) {
+            foreach ($name in @('Directory.Build.props', 'Directory.Build.targets')) {
+                if (Test-Path -LiteralPath (Join-Path $dir $name)) { throw "Implicit MSBuild import can redirect the reviewed SDK headers: $(Join-Path $dir $name)" }
+            }
+        }
     }
 }
 function Invoke-AeDaeHeaderCheck {
@@ -13,9 +25,9 @@
     $manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json
     foreach ($header in $manifest.headers.PSObject.Properties) { $path = Join-Path $IncludeRoot $header.Name; if (-not (Test-Path $path -PathType Leaf)) { throw "Required official contract header is missing: $path" }; $actual=(Get-FileHash $path -Algorithm SHA256).Hash; if($actual -ne $header.Value){throw "$($header.Name) hash mismatch. Expected $($header.Value), got $actual."} }
     $plugin=Get-Content (Join-Path $IncludeRoot 'webauthnplugin.h') -Raw; $auth=Get-Content (Join-Path $IncludeRoot 'pluginauthenticator.h') -Raw
+    foreach($symbol in $manifest.forbiddenUnprefixedSymbols){if($plugin -match "(?<!EXPERIMENTAL_)$([regex]::Escape($symbol))\("){throw "SECURITY CONTRACT CHANGE: unprefixed experimental API detected, new review required: $symbol"}}
     foreach($symbol in @('WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS','WebAuthNPluginAddAuthenticator(','EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(','WebAuthNPluginPerformUserVerification(','EXPERIMENTAL_WebAuthNPluginPerformUserVerification2(')){if(-not $plugin.Contains($symbol)){throw "Missing required WebAuthn Plugin API symbol: $symbol"}}
     if(-not $auth.Contains('IPluginAuthenticator')){throw 'Missing IPluginAuthenticator token.'}; $iid='MIDL_INTERFACE("'+$manifest.stableInterface.iid+'")';$start=$auth.IndexOf($iid);if($start -lt 0){throw 'Unexpected IPluginAuthenticator IID declaration.'};$end=$auth.IndexOf('    };',$start);if($end -lt 0){throw 'Unexpected IPluginAuthenticator declaration terminator.'};$body=$auth.Substring($start,$end-$start);$last=-1;foreach($m in $manifest.stableInterface.methods){$p=$body.IndexOf("$m(");if($p -lt 0 -or $p -le $last){throw 'Unexpected IPluginAuthenticator operation method order.'};$last=$p}
-    foreach($symbol in $manifest.forbiddenUnprefixedSymbols){if($plugin -match "(?<!EXPERIMENTAL_)$([regex]::Escape($symbol))\("){throw "Unprefixed experimental API detected: $symbol"}}
 }
 function Invoke-AeDaeSourceCheck {
     # ADR-001: EXPERIMENTAL_-prefixed APIs are compile-time prohibited. The header check proves the
@@ -24,11 +36,16 @@
     param([string]$Root)
     $targets = @()
     $srcRoot = Join-Path $Root 'src'
-    if (Test-Path $srcRoot) { $targets += Get-ChildItem $srcRoot -Recurse -File }
-    foreach ($dir in @('build', 'artifacts')) {
+    if (-not (Test-Path -LiteralPath $srcRoot -PathType Container)) { throw "Source root is missing: $srcRoot" }
+    $targets += Get-ChildItem -LiteralPath $srcRoot -Recurse -File -Force
+    $targets += Get-ChildItem -Path (Join-Path $Root '*') -File -Force -Include '*.sln', '*.props', '*.targets', '*.rsp'
+    foreach ($dir in @('build', 'tests')) {
         $path = Join-Path $Root $dir
-        if (Test-Path $path) { $targets += Get-ChildItem $path -Recurse -File -Include '*.map', '*.vcxproj', '*.props', '*.def' }
+        # Documentation and PowerShell are not compiled, and the guard tests must name what they reject.
+        if (Test-Path $path) { $targets += Get-ChildItem -LiteralPath $path -Recurse -File -Force | Where-Object { $_.Extension -notin @('.md', '.ps1') } }
     }
+    $path = Join-Path $Root 'artifacts'
+    if (Test-Path $path) { $targets += Get-ChildItem $path -Recurse -File -Force -Include '*.map', '*.vcxproj', '*.props', '*.def' }
     foreach ($file in $targets) {
         if (Select-String -LiteralPath $file.FullName -Pattern 'EXPERIMENTAL_' -SimpleMatch -Quiet -ErrorAction Stop) {
             throw "Prohibited EXPERIMENTAL_ API reference (ADR-001) in: $($file.FullName)"
--- a/scripts/test-webauthnplugin-contract-guard.ps1
+++ b/scripts/test-webauthnplugin-contract-guard.ps1
@@ -4,5 +4,51 @@
 $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null;try{Set-Content (Join-Path $temp 'src\Prohibited.cpp') 'HRESULT h = EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(nullptr, nullptr);';try{Invoke-AeDaeSourceCheck $temp;throw 'Expected prohibited EXPERIMENTAL_ reference'}catch{if($_.Exception.Message -notlike 'Prohibited EXPERIMENTAL_ API reference*'){throw}}}finally{Remove-Item $temp -Recurse -Force}
 $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null;try{Set-Content (Join-Path $temp 'src\Vault.cpp') '#include "sqlite3.h"';try{Invoke-AeDaeSourceCheck $temp;throw 'Expected prohibited SQLite reference'}catch{if($_.Exception.Message -notlike 'Prohibited SQLite dependency reference*'){throw}}}finally{Remove-Item $temp -Recurse -Force}
 $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null;$lock=$null;try{$locked=Join-Path $temp 'src\Locked.cpp';Set-Content $locked '// clean source';$lock=[IO.File]::Open($locked,'Open','Read','None');try{Invoke-AeDaeSourceCheck $temp;throw 'Expected unreadable source to fail closed'}catch{if($_.Exception.Message -like 'Expected unreadable source*' -or $_.Exception.Message -like 'Prohibited*'){throw}}}finally{if($lock){$lock.Dispose()};Remove-Item $temp -Recurse -Force}
+# Redirecting the reviewed SDK headers must fail, whichever MSBuild mechanism is used.
+$pin="<WindowsTargetPlatformVersion>$sdk</WindowsTargetPlatformVersion>"
+$redirects=[ordered]@{
+    'conditional second pin'="$pin<WindowsTargetPlatformVersion Condition=`"true`">10.0.1.0</WindowsTargetPlatformVersion>"
+    'conditional parent'="<PropertyGroup Condition=`"false`">$pin</PropertyGroup>"
+    'commented pin'="<!--$pin-->"
+    'SDK directory override'="$pin<WindowsSdkDir>C:\other</WindowsSdkDir>"
+    'include path override'="$pin<AdditionalIncludeDirectories>C:\other</AdditionalIncludeDirectories>"
+    'extra import'="$pin<Import Project=`"other.props`" />"
+    'implicit import'=$pin
+}
+foreach($case in $redirects.GetEnumerator()){
+    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'build')|Out-Null
+    try{
+        $project=Join-Path $temp 'build\Fixture.vcxproj';Set-Content $project "<Project>$($case.Value)</Project>"
+        if($case.Key -eq 'implicit import'){Invoke-AeDaeProjectSdkCheck @($project) $manifest;Set-Content (Join-Path $temp 'Directory.Build.props') '<Project />'}
+        $message=$null;try{Invoke-AeDaeProjectSdkCheck @($project) $manifest}catch{$message=$_.Exception.Message}
+        if($message -notlike 'Pinned build project*' -and $message -notlike 'Implicit MSBuild import*'){throw "Expected SDK redirect rejection for $($case.Key), got: $message"}
+    }finally{Remove-Item $temp -Recurse -Force}
+}
+# A prohibited name must be found wherever a compiled or build input can live.
+foreach($relative in @('src\hidden.cpp','build\a.cpp','build\a.h','build\a.targets','tests\a.cpp','Directory.Build.targets')){
+    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));foreach($dir in @('src','build','tests')){New-Item -ItemType Directory (Join-Path $temp $dir)|Out-Null}
+    try{
+        $file=Join-Path $temp $relative;Set-Content $file 'EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(nullptr, nullptr);'
+        if($relative -like '*hidden*'){(Get-Item $file).Attributes='Hidden'}
+        $message=$null;try{Invoke-AeDaeSourceCheck $temp}catch{$message=$_.Exception.Message}
+        if($message -notlike 'Prohibited EXPERIMENTAL_ API reference*'){throw "Expected prohibited reference rejection for $relative, got: $message"}
+    }finally{Remove-Item $temp -Recurse -Force}
+}
+$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
+try{$message=$null;try{Invoke-AeDaeSourceCheck $temp}catch{$message=$_.Exception.Message};if($message -notlike 'Source root is missing*'){throw "Expected missing source root rejection, got: $message"}}finally{Remove-Item $temp -Recurse -Force}
+# T-018 MED-02: a stabilized v2 name is a contract change; an absent one is a missing symbol. The
+# temporary manifest pins the mutated copy so that the symbol checks, not the hashes, decide.
+foreach($case in @{stabilized='WebAuthNPluginAddAuthenticator2(';absent='RemovedForTest('}.GetEnumerator()){
+    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
+    try{
+        foreach($copy in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){Copy-Item (Join-Path $live $copy) (Join-Path $temp $copy)}
+        $header=Join-Path $temp 'webauthnplugin.h';Set-Content $header ((Get-Content $header -Raw).Replace('EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(',$case.Value))
+        $mutated=Get-Content $manifest -Raw|ConvertFrom-Json;$mutated.headers.'webauthnplugin.h'=(Get-FileHash $header -Algorithm SHA256).Hash
+        $mutatedManifest=Join-Path $temp 'manifest.json';$mutated|ConvertTo-Json -Depth 5|Set-Content $mutatedManifest
+        $expected=if($case.Key -eq 'stabilized'){'SECURITY CONTRACT CHANGE:*'}else{'Missing required WebAuthn Plugin API symbol*'}
+        $message=$null;try{Invoke-AeDaeHeaderCheck $temp $mutatedManifest}catch{$message=$_.Exception.Message}
+        if($message -notlike $expected){throw "Expected '$expected' for the $($case.Key) symbol, got: $message"}
+    }finally{Remove-Item $temp -Recurse -Force}
+}
 Invoke-AeDaeSourceCheck $root
 Write-Output 'WebAuthn contract guard negative tests passed'
```
