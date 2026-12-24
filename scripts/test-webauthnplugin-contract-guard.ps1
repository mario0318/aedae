$root=Split-Path $PSScriptRoot -Parent;$manifest=Join-Path $root 'reports\webauthnplugin-abi-manifest.json';Import-Module (Join-Path $PSScriptRoot 'ContractCheck.psm1') -Force;$sdk=(Get-Content $manifest -Raw|ConvertFrom-Json).sdkVersion;$live=Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10\Include\$sdk\um"
try{Invoke-AeDaeProjectSdkCheck @((Join-Path $root 'tests\fixtures\WindowsSdkVersionMismatch.vcxproj')) $manifest;throw 'Expected SDK mismatch'}catch{if($_.Exception.Message -notlike 'Pinned build project targets*'){throw}}
foreach($header in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null;try{foreach($copy in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){Copy-Item (Join-Path $live $copy) (Join-Path $temp $copy)};Add-Content (Join-Path $temp $header) '// mutation';try{Invoke-AeDaeHeaderCheck $temp $manifest;throw 'Expected header mismatch'}catch{if($_.Exception.Message -notlike "$header hash mismatch*"){throw}}}finally{Remove-Item $temp -Recurse -Force}}
$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null;try{Set-Content (Join-Path $temp 'src\Prohibited.cpp') 'HRESULT h = EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(nullptr, nullptr);';try{Invoke-AeDaeSourceCheck $temp;throw 'Expected prohibited EXPERIMENTAL_ reference'}catch{if($_.Exception.Message -notlike 'Prohibited EXPERIMENTAL_ API reference*'){throw}}}finally{Remove-Item $temp -Recurse -Force}
$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null;try{Set-Content (Join-Path $temp 'src\Vault.cpp') '#include "sqlite3.h"';try{Invoke-AeDaeSourceCheck $temp;throw 'Expected prohibited SQLite reference'}catch{if($_.Exception.Message -notlike 'Prohibited SQLite dependency reference*'){throw}}}finally{Remove-Item $temp -Recurse -Force}
$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null;$lock=$null;try{$locked=Join-Path $temp 'src\Locked.cpp';Set-Content $locked '// clean source';$lock=[IO.File]::Open($locked,'Open','Read','None');try{Invoke-AeDaeSourceCheck $temp;throw 'Expected unreadable source to fail closed'}catch{if($_.Exception.Message -like 'Expected unreadable source*' -or $_.Exception.Message -like 'Prohibited*'){throw}}}finally{if($lock){$lock.Dispose()};Remove-Item $temp -Recurse -Force}
# Redirecting the reviewed SDK headers must fail, whichever MSBuild mechanism is used.
$pin="<WindowsTargetPlatformVersion>$sdk</WindowsTargetPlatformVersion>"
$redirects=[ordered]@{
    'conditional second pin'="$pin<WindowsTargetPlatformVersion Condition=`"true`">10.0.1.0</WindowsTargetPlatformVersion>"
    'conditional parent'="<PropertyGroup Condition=`"false`">$pin</PropertyGroup>"
    'commented pin'="<!--$pin-->"
    'SDK directory override'="$pin<WindowsSdkDir>C:\other</WindowsSdkDir>"
    'include path override'="$pin<AdditionalIncludeDirectories>C:\other</AdditionalIncludeDirectories>"
    'extra import'="$pin<Import Project=`"other.props`" />"
    'implicit import'=$pin
}
foreach($case in $redirects.GetEnumerator()){
    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'build')|Out-Null
    try{
        $project=Join-Path $temp 'build\Fixture.vcxproj';Set-Content $project "<Project>$($case.Value)</Project>"
        if($case.Key -eq 'implicit import'){Invoke-AeDaeProjectSdkCheck @($project) $manifest;Set-Content (Join-Path $temp 'Directory.Build.props') '<Project />'}
        $message=$null;try{Invoke-AeDaeProjectSdkCheck @($project) $manifest}catch{$message=$_.Exception.Message}
        if($message -notlike 'Pinned build project*' -and $message -notlike 'Implicit MSBuild import*'){throw "Expected SDK redirect rejection for $($case.Key), got: $message"}
    }finally{Remove-Item $temp -Recurse -Force}
}
# A prohibited name must be found wherever a compiled or build input can live.
foreach($relative in @('src\hidden.cpp','build\a.cpp','build\a.h','build\a.targets','tests\a.cpp','Directory.Build.targets')){
    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));foreach($dir in @('src','build','tests')){New-Item -ItemType Directory (Join-Path $temp $dir)|Out-Null}
    try{
        $file=Join-Path $temp $relative;Set-Content $file 'EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(nullptr, nullptr);'
        if($relative -like '*hidden*'){(Get-Item $file).Attributes='Hidden'}
        $message=$null;try{Invoke-AeDaeSourceCheck $temp}catch{$message=$_.Exception.Message}
        if($message -notlike 'Prohibited EXPERIMENTAL_ API reference*'){throw "Expected prohibited reference rejection for $relative, got: $message"}
    }finally{Remove-Item $temp -Recurse -Force}
}
$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
try{$message=$null;try{Invoke-AeDaeSourceCheck $temp}catch{$message=$_.Exception.Message};if($message -notlike 'Source root is missing*'){throw "Expected missing source root rejection, got: $message"}}finally{Remove-Item $temp -Recurse -Force}
# T-018 MED-02: a stabilized v2 name is a contract change; an absent one is a missing symbol. The
# temporary manifest pins the mutated copy so that the symbol checks, not the hashes, decide.
foreach($case in @{stabilized='WebAuthNPluginAddAuthenticator2(';absent='RemovedForTest('}.GetEnumerator()){
    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
    try{
        foreach($copy in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){Copy-Item (Join-Path $live $copy) (Join-Path $temp $copy)}
        $header=Join-Path $temp 'webauthnplugin.h';Set-Content $header ((Get-Content $header -Raw).Replace('EXPERIMENTAL_WebAuthNPluginAddAuthenticator2(',$case.Value))
        $mutated=Get-Content $manifest -Raw|ConvertFrom-Json;$mutated.headers.'webauthnplugin.h'=(Get-FileHash $header -Algorithm SHA256).Hash
        $mutatedManifest=Join-Path $temp 'manifest.json';$mutated|ConvertTo-Json -Depth 5|Set-Content $mutatedManifest
        $expected=if($case.Key -eq 'stabilized'){'SECURITY CONTRACT CHANGE:*'}else{'Missing required WebAuthn Plugin API symbol*'}
        $message=$null;try{Invoke-AeDaeHeaderCheck $temp $mutatedManifest}catch{$message=$_.Exception.Message}
        if($message -notlike $expected){throw "Expected '$expected' for the $($case.Key) symbol, got: $message"}
    }finally{Remove-Item $temp -Recurse -Force}
}
# ADR-001: the v2 names stay prohibited without the prefix, including as a runtime lookup string.
$temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory (Join-Path $temp 'src')|Out-Null
try{
    $file=Join-Path $temp 'src\Lookup.cpp'
    foreach($name in @('WebAuthNPluginAddAuthenticator','WebAuthNPluginPerformUserVerification','WebAuthNPluginUpdateAuthenticatorDetails','WEBAUTHN_PLUGIN_ADD_AUTHENTICATOR_OPTIONS','WEBAUTHN_PLUGIN_USER_VERIFICATION_REQUEST','WEBAUTHN_PLUGIN_UPDATE_AUTHENTICATOR_DETAILS')){
        $v2=if($name -clike 'WEBAUTHN_*'){"${name}_2"}else{"${name}2"}
        Set-Content $file "GetProcAddress(module, `"$name`");";Invoke-AeDaeSourceCheck $temp
        Set-Content $file "GetProcAddress(module, `"$v2`");"
        $message=$null;try{Invoke-AeDaeSourceCheck $temp}catch{$message=$_.Exception.Message}
        if($message -notlike 'Prohibited WebAuthn plugin v2 API reference*'){throw "Expected prohibited v2 reference rejection for $v2, got: $message"}
    }
}finally{Remove-Item $temp -Recurse -Force}
# Each v2 function losing its prefix must be reported as a contract change.
foreach($name in @('WebAuthNPluginAddAuthenticator2','WebAuthNPluginPerformUserVerification2','WebAuthNPluginUpdateAuthenticatorDetails2')){
    $temp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $temp|Out-Null
    try{
        foreach($copy in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){Copy-Item (Join-Path $live $copy) (Join-Path $temp $copy)}
        $header=Join-Path $temp 'webauthnplugin.h';Set-Content $header ((Get-Content $header -Raw).Replace("EXPERIMENTAL_$name(","$name("))
        $mutated=Get-Content $manifest -Raw|ConvertFrom-Json;$mutated.headers.'webauthnplugin.h'=(Get-FileHash $header -Algorithm SHA256).Hash
        $mutatedManifest=Join-Path $temp 'manifest.json';$mutated|ConvertTo-Json -Depth 5|Set-Content $mutatedManifest
        $message=$null;try{Invoke-AeDaeHeaderCheck $temp $mutatedManifest}catch{$message=$_.Exception.Message}
        if($message -notlike "SECURITY CONTRACT CHANGE:*$name"){throw "Expected a contract change for $name, got: $message"}
    }finally{Remove-Item $temp -Recurse -Force}
}
Invoke-AeDaeSourceCheck $root
Write-Output 'WebAuthn contract guard negative tests passed'
