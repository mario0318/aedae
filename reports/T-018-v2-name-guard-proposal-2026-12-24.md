# Block the v2 plugin names without their prefix

Date: 2026-12-24
Status: the owner accepted it on 2026-12-24. It lands through a pull request that needs the owner's approval.
Covers: the source-scan gap recorded under T-018 on 2026-12-24. Pairs with
`ADR-001-amendment-draft-2026-12-24.md`.

## The gap

The source scan looks for `EXPERIMENTAL_`. Current Windows exports the v2 functions without that
prefix, so `GetProcAddress(module, "WebAuthNPluginAddAuthenticator2")` passes the scan today and would
resolve on an up-to-date machine. Nothing in `src/`, `build/` or `tests/` does this now, apart from the
fixture in `tests/source-policy.ps1`, which the scan skips on purpose.

Separately, the manifest's `forbiddenUnprefixedSymbols` lists two of the three v2 functions.
`WebAuthNPluginUpdateAuthenticatorDetails2` is missing, so that one losing its prefix would not be
reported as a contract change. The header hash would still stop the build.

## What the patch changes

`ContractCheck.psm1` also rejects the three v2 function names and three v2 structure names, prefixed or
not. The manifest gains the missing function; its header hashes do not change. The guard tests check
that all six names are rejected, that their v1 counterparts are accepted, and that each v2 function
losing its prefix reports `SECURITY CONTRACT CHANGE`.

It still does not catch a name built from split strings, or a lookup by export ordinal.

## Evidence

Run on scratch copies of `main` at `a819ecb` with the pinned 7705 headers.

| Check | Current guard | Patched guard |
| --- | --- | --- |
| Run-time lookup of a v2 name | **accepted** | rejected |
| All new guard tests | fail at the first v2 name | pass |
| `verify-webauthnplugin-contract.ps1` | pass | pass |
| `tests/source-policy.ps1` | pass | pass |
| `tests/contract-locked-propagation.ps1` | pass | pass |

"Current" results for the last three come from the CI run on `766a853`, which has the same tree. The
full Debug and Release builds have not been run with this patch. No compiled code changes, but the scan
also reads generated `.map` files, so they should pass before merging. The contract job in CI runs them.

## To apply

1. Save the diff below as a file and run `git apply` on it, in a pull request the human owner approves.
2. Wait for both pinned contract build jobs.
3. Record the new hashes. With CRLF line endings, as checked out on Windows, they are:

```text
8101BEA334236C5E12F33A45A3D29CB4DFD9AE1B7CF466C59A36F810D0A68470  scripts/ContractCheck.psm1
5064360E4637BD54F959E0D99F69862C3F12850463DAB7B4F2D1E537652D4E2E  scripts/test-webauthnplugin-contract-guard.ps1
FD235057BD300964FDF7DAB5EE37515EDF63BCA18DFBBAFA016F917915D9CA25  reports/webauthnplugin-abi-manifest.json
```

```diff
--- a/reports/webauthnplugin-abi-manifest.json
+++ b/reports/webauthnplugin-abi-manifest.json
@@ -4,5 +4,5 @@
   "headers": { "webauthn.h": "FB575592CE15D8F672386AAB5E6B3D3AAC101F4EC11A8C52C8085CD6D59A9665", "webauthnplugin.h": "8B8897A5FE7D4575B5DE8287C7F0E79CED3D96CAF6D273BC7E473E225AC873B8", "pluginauthenticator.h": "3B5C60E4972AA9FCD3BD6499335F5BE241A757DD628E231FF0AE7ADBC7F859E7" },
   "stableInterface": { "iid": "d26bcf6f-b54c-43ff-9f06-d5bf148625f7", "methods": ["MakeCredential", "GetAssertion", "CancelOperation", "GetLockStatus"] },
   "productIdentifiers": { "aaguid": "37d56046-0073-4dd1-9e00-fa65c45fff4f", "clsid": "c962d69e-322b-4098-94a7-e08d366bbba4" },
-  "forbiddenUnprefixedSymbols": ["WebAuthNPluginAddAuthenticator2", "WebAuthNPluginPerformUserVerification2"]
+  "forbiddenUnprefixedSymbols": ["WebAuthNPluginAddAuthenticator2", "WebAuthNPluginPerformUserVerification2", "WebAuthNPluginUpdateAuthenticatorDetails2"]
 }
--- a/scripts/ContractCheck.psm1
+++ b/scripts/ContractCheck.psm1
@@ -30,7 +30,8 @@ function Invoke-AeDaeHeaderCheck {
     if(-not $auth.Contains('IPluginAuthenticator')){throw 'Missing IPluginAuthenticator token.'}; $iid='MIDL_INTERFACE("'+$manifest.stableInterface.iid+'")';$start=$auth.IndexOf($iid);if($start -lt 0){throw 'Unexpected IPluginAuthenticator IID declaration.'};$end=$auth.IndexOf('    };',$start);if($end -lt 0){throw 'Unexpected IPluginAuthenticator declaration terminator.'};$body=$auth.Substring($start,$end-$start);$last=-1;foreach($m in $manifest.stableInterface.methods){$p=$body.IndexOf("$m(");if($p -lt 0 -or $p -le $last){throw 'Unexpected IPluginAuthenticator operation method order.'};$last=$p}
 }
 function Invoke-AeDaeSourceCheck {
-    # ADR-001: EXPERIMENTAL_-prefixed APIs are compile-time prohibited. The header check proves the
+    # ADR-001: the v2 plugin APIs are prohibited, with or without the EXPERIMENTAL_ prefix. Newer SDKs and
+    # Windows builds expose them unprefixed, so the names are listed here too. The header check proves the
     # SDK still prefixes them; this proves our own sources never reference one. See
     # reports/lifecycle-security-review.md F8 and tasks.md T-018 MED-05.
     param([string]$Root)
@@ -50,6 +51,11 @@ function Invoke-AeDaeSourceCheck {
         if (Select-String -LiteralPath $file.FullName -Pattern 'EXPERIMENTAL_' -SimpleMatch -Quiet -ErrorAction Stop) {
             throw "Prohibited EXPERIMENTAL_ API reference (ADR-001) in: $($file.FullName)"
         }
+        foreach ($token in @('WebAuthNPluginAddAuthenticator2', 'WebAuthNPluginPerformUserVerification2', 'WebAuthNPluginUpdateAuthenticatorDetails2', 'WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS_2', 'WEBAUTHN_PLUGIN_USER_VERIFICATION_REQUEST_2', 'WEBAUTHN_PLUGIN_UPDATE_AUTHENTICATOR_DETAILS_2')) {
+            if (Select-String -LiteralPath $file.FullName -Pattern $token -SimpleMatch -Quiet -ErrorAction Stop) {
+                throw "Prohibited WebAuthn plugin v2 API reference (ADR-001) in: $($file.FullName)"
+            }
+        }
         # ADR-002: SQLite is not an approved dependency. The amalgamation may still sit untracked
         # under external/, so a prose ban is not enough — fail the build on any reference to it.
         foreach ($token in @('sqlite3.h', 'sqlite3.c', 'sqlite3ext.h', 'sqlite-amalgamation')) {
--- a/scripts/test-webauthnplugin-contract-guard.ps1
+++ b/scripts/test-webauthnplugin-contract-guard.ps1
@@ -50,5 +50,29 @@ foreach($case in @{stabilized='WebAuthNPluginAddAuthenticator2(';absent='Removed
         if($message -notlike $expected){throw "Expected '$expected' for the $($case.Key) symbol, got: $message"}
     }finally{Remove-Item $temp -Recurse -Force}
 }
+# ADR-001: the v2 names stay prohibited without the prefix, including as a runtime lookup string.
+$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null
+try{
+    $file=Join-Path $temp 'src\Lookup.cpp'
+    foreach($name in @('WebAuthNPluginAddAuthenticator','WebAuthNPluginPerformUserVerification','WebAuthNPluginUpdateAuthenticatorDetails','WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS','WEBAUTHN_PLUGIN_USER_VERIFICATION_REQUEST','WEBAUTHN_PLUGIN_UPDATE_AUTHENTICATOR_DETAILS')){
+        $v2=if($name -clike 'WEBAUTHN_*'){"${name}_2"}else{"${name}2"}
+        Set-Content $file "GetProcAddress(module, `"$name`");";Invoke-AeDaeSourceCheck $temp
+        Set-Content $file "GetProcAddress(module, `"$v2`");"
+        $message=$null;try{Invoke-AeDaeSourceCheck $temp}catch{$message=$_.Exception.Message}
+        if($message -notlike 'Prohibited WebAuthn plugin v2 API reference*'){throw "Expected prohibited v2 reference rejection for $v2, got: $message"}
+    }
+}finally{Remove-Item $temp -Recurse -Force}
+# Each v2 function losing its prefix must be reported as a contract change.
+foreach($name in @('WebAuthNPluginAddAuthenticator2','WebAuthNPluginPerformUserVerification2','WebAuthNPluginUpdateAuthenticatorDetails2')){
+    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
+    try{
+        foreach($copy in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){Copy-Item (Join-Path $live $copy) (Join-Path $temp $copy)}
+        $header=Join-Path $temp 'webauthnplugin.h';Set-Content $header ((Get-Content $header -Raw).Replace("EXPERIMENTAL_$name(","$name("))
+        $mutated=Get-Content $manifest -Raw|ConvertFrom-Json;$mutated.headers.'webauthnplugin.h'=(Get-FileHash $header -Algorithm SHA256).Hash
+        $mutatedManifest=Join-Path $temp 'manifest.json';$mutated|ConvertTo-Json -Depth 5|Set-Content $mutatedManifest
+        $message=$null;try{Invoke-AeDaeHeaderCheck $temp $mutatedManifest}catch{$message=$_.Exception.Message}
+        if($message -notlike "SECURITY CONTRACT CHANGE:*$name"){throw "Expected a contract change for $name, got: $message"}
+    }finally{Remove-Item $temp -Recurse -Force}
+}
 Invoke-AeDaeSourceCheck $root
 Write-Output 'WebAuthn contract guard negative tests passed'
```
