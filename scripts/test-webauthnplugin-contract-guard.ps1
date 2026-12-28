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
# Each case below removes one protection's reason to pass, and must fail with that protection's message.
function Use-Fixture([scriptblock]$Body){
    $fixture=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $fixture|Out-Null
    try{& $Body $fixture}finally{Remove-Item -LiteralPath $fixture -Recurse -Force}
}
function Assert-Rejected([string]$Name,[string]$Expected,[scriptblock]$Action){
    $message=$null;try{& $Action|Out-Null}catch{$message=$_.Exception.Message}
    if($message -notlike $Expected){throw "Expected '$Expected' for $Name, got: $message"}
}
function Add-File([string]$Path,[string]$Text='// clean'){New-Item -ItemType Directory (Split-Path $Path -Parent) -Force|Out-Null;[IO.File]::WriteAllText($Path,$Text)}
foreach($name in @('WindowsSDKVersion','UniversalCRTSdkDir','IncludePath','ExternalIncludePath','AdditionalOptions')){Use-Fixture {param($t)
    $project=Join-Path $t 'Fixture.vcxproj';Set-Content $project "<Project>$pin<$name>C:\other</$name></Project>"
    Assert-Rejected $name 'Pinned build project can redirect*' {Invoke-AeDaeProjectSdkCheck @($project) $manifest}
}}
Use-Fixture {param($t)
    $project=Join-Path $t 'build\Fixture.vcxproj';Add-File $project "<Project>$pin</Project>";Add-File (Join-Path $t 'Directory.Build.targets') '<Project />'
    Assert-Rejected 'Directory.Build.targets' 'Implicit MSBuild import*' {Invoke-AeDaeProjectSdkCheck @($project) $manifest}
}
# Build files: a clean copy passes, then any changed, missing or extra MSBuild input is refused.
$pins=@((Get-Content $manifest -Raw|ConvertFrom-Json).buildFiles.PSObject.Properties.Name)
function Copy-BuildFiles([string]$Target){foreach($file in $pins){$to=Join-Path $Target $file;New-Item -ItemType Directory (Split-Path $to -Parent) -Force|Out-Null;Copy-Item -LiteralPath (Join-Path $root $file) $to}}
Use-Fixture {param($t)
    Copy-BuildFiles $t;Invoke-AeDaeBuildFileCheck $t $manifest
    foreach($file in $pins){
        $path=Join-Path $t $file;$bytes=[IO.File]::ReadAllBytes($path)
        [IO.File]::WriteAllText($path,[Text.Encoding]::UTF8.GetString($bytes)+' ')
        Assert-Rejected "changed $file" 'Pinned build file changed*' {Invoke-AeDaeBuildFileCheck $t $manifest}
        Remove-Item -LiteralPath $path
        Assert-Rejected "missing $file" 'Pinned build file is missing*' {Invoke-AeDaeBuildFileCheck $t $manifest}
        [IO.File]::WriteAllBytes($path,$bytes)
    }
    foreach($file in $pins){$path=Join-Path $t $file;[IO.File]::WriteAllText($path,[IO.File]::ReadAllText($path).Replace("`r`n","`n"))}
    Invoke-AeDaeBuildFileCheck $t $manifest
    foreach($extra in @('build\AeDaePlugin.vcxproj.user','build\Other.vcxproj','build\obj\AeDaePlugin.vcxproj.x.props')){
        $path=Join-Path $t $extra;Add-File $path '<Project />'
        Assert-Rejected $extra 'Unpinned file in the build folder*' {Invoke-AeDaeBuildFileCheck $t $manifest}
        Remove-Item -LiteralPath $path;if($extra -like 'build\obj\*'){Remove-Item -LiteralPath (Join-Path $t 'build\obj')}
    }
    foreach($extra in @('Directory.Build.props','Directory.Build.targets','Directory.Build.rsp','Directory.Solution.props','Directory.Packages.props','before.AeDae.sln.targets','MSBuild.rsp','Other.sln','Root.vcxproj','AeDae.sln.user')){
        $path=Join-Path $t $extra;Add-File $path '<Project />'
        Assert-Rejected $extra 'Implicit or unpinned MSBuild input*' {Invoke-AeDaeBuildFileCheck $t $manifest}
        Remove-Item -LiteralPath $path
    }
    $nested=Join-Path $t 'nested';Copy-BuildFiles $nested;Add-File (Join-Path $t 'Directory.Build.rsp') ''
    Assert-Rejected 'parent Directory.Build.rsp' 'Implicit or unpinned MSBuild input*' {Invoke-AeDaeBuildFileCheck $nested $manifest}
    Remove-Item -LiteralPath (Join-Path $t 'Directory.Build.rsp')
    foreach($place in @($nested,$t)){$path=Join-Path $place 'NuGet.Config';Add-File $path '<configuration />'
        Assert-Rejected "nuget.config in $place" 'NuGet configuration can redirect*' {Invoke-AeDaeBuildFileCheck $nested $manifest};Remove-Item -LiteralPath $path}
    $unpinned=Get-Content $manifest -Raw|ConvertFrom-Json;$unpinned.buildFiles=[pscustomobject]@{};$path=Join-Path $t 'manifest.json';$unpinned|ConvertTo-Json -Depth 5|Set-Content $path
    Assert-Rejected 'empty build pins' 'Build file pins are missing*' {Invoke-AeDaeBuildFileCheck $nested $path}
}
# Source scan: every location, both encodings, and a bracketed path.
$bad='WebAuthNPluginAddAuthenticator2'
foreach($relative in @('Root.cpp','Root.h','Root.vcxproj','Root.sln','Root.props','Root.rsp','external\v2.cpp','packaging\v2.h','build\v2.md','tests\v2.ps1','src\readme.md','artifacts\Debug\v2.map','scripts\v2.ps1','.github\v2.yml','objects\v2.cpp','reports.cpp','src\obj\v2.cpp','src\web\v2.cpp')){Use-Fixture {param($t)
    Add-File (Join-Path $t 'src\ok.cpp');Invoke-AeDaeSourceCheck $t;Add-File (Join-Path $t $relative) $bad
    Assert-Rejected $relative 'Prohibited WebAuthn plugin v2 API reference*' {Invoke-AeDaeSourceCheck $t}
}}
Use-Fixture {param($t)
    $path=Join-Path $t 'src\case.cpp';foreach($name in @($bad.ToLowerInvariant(),$bad.ToUpperInvariant())){Add-File $path $name;Assert-Rejected "name written $name" 'Prohibited WebAuthn*' {Invoke-AeDaeSourceCheck $t}}
}
Use-Fixture {param($t)
    $path=Join-Path $t 'src\wide.cpp';Add-File $path;foreach($big in @($false,$true)){[IO.File]::WriteAllText($path,$bad,[Text.UnicodeEncoding]::new($big,$false));Assert-Rejected 'UTF-16 without a mark' 'Prohibited WebAuthn*' {Invoke-AeDaeSourceCheck $t}}
}
Use-Fixture {param($t)
    $bracket=Join-Path $t 'a[1]';Add-File (Join-Path $bracket 'src\ok.cpp');Add-File (Join-Path $bracket 'build\v2.cpp') $bad
    Assert-Rejected 'bracketed path' 'Prohibited WebAuthn*' {Invoke-AeDaeSourceCheck $bracket}
}
Use-Fixture {param($t)
    $repo=Join-Path $t 'repo';$outside=Join-Path $t 'outside';Add-File (Join-Path $repo 'src\ok.cpp');Add-File (Join-Path $outside 'v2.cpp') $bad
    $link=Join-Path $repo 'src\link';New-Item -ItemType Junction -Path $link -Value $outside|Out-Null
    try{Assert-Rejected 'junction' 'Links are not allowed*' {Invoke-AeDaeSourceCheck $repo}}finally{[IO.Directory]::Delete($link)}
    # mklink works in Developer Mode, where New-Item in Windows PowerShell 5.1 still asks for an administrator.
    cmd /c mklink /D $link $outside 2>&1|Out-Null
    if($LASTEXITCODE -ne 0){if($env:CI){throw 'CI could not create a symbolic link to test'};Write-Output 'NOT TESTED symbolic links: creating one needs Developer Mode or an administrator';return}
    try{Assert-Rejected 'folder symbolic link' 'Links are not allowed*' {Invoke-AeDaeSourceCheck $repo}}finally{[IO.Directory]::Delete($link)}
    $link="$link.cpp";cmd /c mklink $link (Join-Path $repo 'src\ok.cpp') 2>&1|Out-Null;if($LASTEXITCODE -ne 0){throw 'Could not create a file symbolic link'}
    try{Assert-Rejected 'file symbolic link' 'Links are not allowed*' {Invoke-AeDaeSourceCheck $repo}}finally{[IO.File]::Delete($link)}
    Write-Output 'PASS symbolic links to a folder and a file refused'
}
# Product identifiers: the header must define exactly the reviewed AAGUID and CLSID.
Use-Fixture {param($t)
    $path=Join-Path $t 'src\Common\Identifiers.h';Assert-Rejected 'no identifier file' 'Product identifier file is missing*' {Invoke-AeDaeIdentifierCheck $t $manifest}
    $text=[IO.File]::ReadAllText((Join-Path $root 'src\Common\Identifiers.h'));$ids=(Get-Content $manifest -Raw|ConvertFrom-Json).productIdentifiers
    foreach($good in @($text,$text.Replace("`r`n","`n"),$text.Replace('{0xc962d69e, 0x322b','{ 0xc962d69e,0x322b'))){Add-File $path $good;Invoke-AeDaeIdentifierCheck $t $manifest}
    $aaguid='kAaguid differs*';$clsid='kPluginClsid differs*';$plain='Only plain definitions*'
    $cases=@(@($ids.aaguid,$ids.aaguid.Replace('37d5','37d6'),$aaguid),@($ids.aaguid,$ids.aaguid.Replace('-','- '),$aaguid),@("$($ids.aaguid)`"","$($ids.aaguid)`" L`"0`"",$aaguid),@('kAaguid','kOther',$aaguid),@('kPluginClsid','kOther',$clsid),
        @('inline constexpr CLSID',"namespace x { inline constexpr CLSID kPluginClsid = {}; }`ninline constexpr CLSID",$clsid),@('inline constexpr CLSID',"namespace x { inline constexpr wchar_t kAaguid[] = L`"x`"; }`ninline constexpr CLSID",$aaguid),
        @('namespace aedae',"#if 0`nnamespace aedae",$plain),@('namespace aedae',"#include `"Other.h`"`nnamespace aedae",$plain),@('namespace aedae',"%:if 0`nnamespace aedae",$plain),@('namespace aedae',"// x`nnamespace aedae",$plain),@('namespace aedae',"/* x */ namespace aedae",$plain),@('L"aeDae"','LR"(aeDae)"',$plain))
    foreach($part in @('0xc962d69e','0x322b','0x4098','0x94','0xa7','0xe0','0x8d','0x36','0x6b','0xbb','0xa4')){$cases+=,@($part,"$($part.Substring(0,$part.Length-1))1",$clsid)}
    foreach($case in $cases){$new=$text.Replace($case[0],$case[1]);if($new -ceq $text){throw "Fixture did not change: $($case[0])"}
        Add-File $path $new;Assert-Rejected "identifiers: $($case[0]) to $($case[1])" $case[2] {Invoke-AeDaeIdentifierCheck $t $manifest}}
    Add-File $path $text
    foreach($name in @('aaguid','clsid')){$changed=Get-Content $manifest -Raw|ConvertFrom-Json;$changed.productIdentifiers.$name='00000000-0000-0000-0000-000000000000';$copy=Join-Path $t 'manifest.json';$changed|ConvertTo-Json -Depth 5|Set-Content $copy
        Assert-Rejected "manifest $name" '*differs from the reviewed manifest*' {Invoke-AeDaeIdentifierCheck $t $copy}}
    $changed.PSObject.Properties.Remove('productIdentifiers');$changed|ConvertTo-Json -Depth 5|Set-Content $copy;Assert-Rejected 'no manifest identifiers' '?*' {Invoke-AeDaeIdentifierCheck $t $copy}
}
# Header contract: interface ID, method order and the exact header list.
foreach($case in @('interface ID','method order','no headers','missing header entry')){Use-Fixture {param($t)
    foreach($copy in @('webauthn.h','webauthnplugin.h','pluginauthenticator.h')){Copy-Item (Join-Path $live $copy) (Join-Path $t $copy)}
    $changed=Get-Content $manifest -Raw|ConvertFrom-Json;$expected='The manifest must pin exactly*'
    if($case -eq 'interface ID'){$changed.stableInterface.iid='00000000-0000-0000-0000-000000000000';$expected='Unexpected IPluginAuthenticator IID*'}
    elseif($case -eq 'method order'){$changed.stableInterface.methods=@('GetAssertion','MakeCredential','CancelOperation','GetLockStatus');$expected='*operation method order*'}
    elseif($case -eq 'no headers'){$changed.headers=[pscustomobject]@{}}
    else{$changed.headers.PSObject.Properties.Remove('webauthn.h')}
    $path=Join-Path $t 'manifest.json';$changed|ConvertTo-Json -Depth 5|Set-Content $path
    Assert-Rejected $case $expected {Invoke-AeDaeHeaderCheck $t $path}
}}
# Restored files: only what NuGet writes may be in obj before the build.
$appObj='obj\AeDaeManagementApp'
Use-Fixture {param($t)
    foreach($file in @('project.assets.json','project.nuget.cache','AeDaeManagementApp.vcxproj.nuget.dgspec.json','AeDaeManagementApp.vcxproj.nuget.g.props','AeDaeManagementApp.vcxproj.nuget.g.targets')){Add-File (Join-Path $t "$appObj\$file")}
    Invoke-AeDaeRestoredFileCheck $t
    foreach($extra in @("$appObj\AeDaeManagementApp.vcxproj.x.targets","$appObj\v2.h","$appObj\Debug\GeneratedProjection\v2.h",'obj\AeDaePlugin\Debug\v2.obj','obj\x.props')){
        $path=Join-Path $t $extra;Add-File $path
        Assert-Rejected $extra 'Unexpected file in obj*' {Invoke-AeDaeRestoredFileCheck $t}
        Remove-Item -LiteralPath $path;for($dir=Split-Path $path -Parent;-not [IO.Directory]::GetFileSystemEntries($dir).Count;$dir=Split-Path $dir -Parent){Remove-Item -LiteralPath $dir}
    }
    Invoke-AeDaeRestoredFileCheck $t
}
# Built files: the compiler's records and the finished programs. A fixture stands in for a build.
$projects=@($pins -like 'build/*.vcxproj')
$msvc=Join-Path (${env:ProgramFiles(x86)}) 'Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\14.44.35207'
$three=@('webauthn.h','webauthnplugin.h','pluginauthenticator.h'|ForEach-Object{"$live\$_"})
function Get-Record([string]$Target,[string]$Project,[string]$Source){Join-Path $Target "obj\$([IO.Path]::GetFileNameWithoutExtension($Project))\Debug\$([IO.Path]::GetFileName($Source)).json"}
function Set-Record([string]$Target,[string]$Project,[string]$Source,[string[]]$Includes,[hashtable]$Other=@{}){
    $data=@{Source=[IO.Path]::GetFullPath((Join-Path $Target "build\$Source")).ToLowerInvariant();ProvidedModule='';Includes=@($Includes|ForEach-Object{$_.ToLowerInvariant()});ImportedModules=@();ImportedHeaderUnits=@()}
    foreach($key in $Other.Keys){$data[$key]=$Other[$key]}
    Add-File (Get-Record $Target $Project $Source) (@{Version='1.2';Data=$data}|ConvertTo-Json -Depth 5)
}
function Get-Sources([string]$Project){[regex]::Matches([IO.File]::ReadAllText((Join-Path $root $Project)),'<ClCompile Include="([^"]+)"')|ForEach-Object{$_.Groups[1].Value}}
function New-Build([string]$Target,[string[]]$Includes=($three+"$msvc\include\vector")){
    foreach($project in $projects){foreach($source in Get-Sources $project){Add-File ([IO.Path]::GetFullPath((Join-Path $Target "build\$source")));Set-Record $Target $project $source $Includes}}
    Add-File (Join-Path $Target 'artifacts\Debug\aeDaePlugin.dll') 'MZ'
}
function Test-Build([string]$Target){Invoke-AeDaeBuiltFileCheck $Target $live $manifest 'Debug'}
Use-Fixture {param($t)
    Copy-BuildFiles $t;New-Build $t;Test-Build $t
    foreach($project in $projects){foreach($source in Get-Sources $project){
        $path=Get-Record $t $project $source;$text=[IO.File]::ReadAllText($path);Remove-Item -LiteralPath $path
        Assert-Rejected "missing record for $source" 'The compiler left no record*' {Test-Build $t};[IO.File]::WriteAllText($path,$text)
    }}
    foreach($header in $three){New-Build $t @($three|Where-Object{$_ -ne $header});Assert-Rejected "$header not opened" 'The compiler did not open the reviewed header*' {Test-Build $t}}
    New-Build $t
    $app='build/AeDaeApp.vcxproj';$main='..\src\App.UI\main.cpp'
    Set-Record $t $app '..\src\extra.cpp' @();Assert-Rejected 'unlisted source' '*source that the project does not list*' {Test-Build $t};Remove-Item -LiteralPath (Get-Record $t $app 'extra.cpp')
    # A package may add its own source, which is scanned; the same record name from elsewhere is refused.
    $extra='..\artifacts\nuget\packages\x\init.cpp';$path=Join-Path $t 'artifacts\nuget\packages\x\init.cpp';Add-File $path;Set-Record $t $app $extra @();Test-Build $t
    [IO.File]::WriteAllText($path,$bad);Assert-Rejected 'package source' 'Prohibited WebAuthn*' {Test-Build $t}
    Set-Record $t $app $extra @() @{Source="$t\artifacts\nuget\packages\..\init.cpp"};Assert-Rejected 'escaping package source' '*source that the project does not list*' {Test-Build $t}
    Remove-Item -LiteralPath (Get-Record $t $app $extra)
    $outside='The compiler opened a file outside*';$unexpected='The compiler opened an unexpected generated file*'
    $cases=@(
        @("$t\src\WebAuthnPlugin.h",'The compiler opened an unreviewed copy*'),@('C:\other\x.h',$outside),@("$t\src\..\..\x.h",$outside),
        @("$env:ProgramFiles\Other\x.h",$outside),@("$env:SystemRoot\System32\x.h",$outside),@("$(Split-Path (Split-Path $live))\10.0.1.0\um\x.h",$outside),@("$msvc\bin\x.h",$outside),
        @("D:$($msvc.Substring(2))\include\x.h",$outside),@("C:\other$($msvc.Substring(2))\include\x.h",$outside),
        @("$t\obj\AeDaeManagementApp\x.h",$unexpected),@("$t\obj\AeDaePlugin\Debug\x.h",$unexpected),@("$t\artifacts\x.h",$unexpected)
    )
    foreach($case in $cases){Set-Record $t $app $main @($case[0]);Assert-Rejected "opened $($case[0])" $case[1] {Test-Build $t}}
    foreach($other in @(@{ProvidedModule='x'},@{PCH='x.pch'},@{ImportedModules=@(@{Name='x'})},@{ImportedHeaderUnits=@(@{Header='x.h'})})){
        Set-Record $t $app $main @() $other;Assert-Rejected "$($other.Keys)" 'Modules and precompiled headers*' {Test-Build $t}
    }
    Set-Record $t $app $main @() @{Source="$t\src\other.cpp"};Assert-Rejected 'record for another source' 'The compiler record is for another source*' {Test-Build $t}
    # Files that the source scan skips are scanned once the compiler opens them.
    foreach($hidden in @('reports\v2.md','web\v2.h',"$appObj\Debug\GeneratedProjection\winrt\v2.h")){
        Add-File (Join-Path $t $hidden) $bad;Invoke-AeDaeSourceCheck $t;Set-Record $t $app $main @("$t\$hidden")
        Assert-Rejected "compiled $hidden" 'Prohibited WebAuthn*' {Test-Build $t}
    }
    Set-Record $t $app $main @("$($msvc.Replace(${env:ProgramFiles(x86)},$env:ProgramFiles))\atlmfc\include\x.h");Test-Build $t
    Set-Record $t $app $main @();Test-Build $t
    foreach($program in @('artifacts\Debug\x.exe','artifacts\Debug\sub\x.dll')){$path=Join-Path $t $program;Add-File $path "MZ$([char]0)$bad"
        Assert-Rejected $program 'Prohibited WebAuthn*' {Test-Build $t};Remove-Item -LiteralPath $path}
    Remove-Item -LiteralPath (Join-Path $t 'artifacts\Debug\aeDaePlugin.dll')
    Assert-Rejected 'no programs' 'No finished programs*' {Test-Build $t}
}
# The verifier itself must run every check above, so a dropped call fails here.
Use-Fixture {param($t)
    Copy-BuildFiles $t;New-Build $t;$verify=Join-Path $t 'scripts\verify-webauthnplugin-contract.ps1';$copy=Join-Path $t 'reports\webauthnplugin-abi-manifest.json'
    New-Item -ItemType Directory (Split-Path $copy -Parent)|Out-Null;Copy-Item -LiteralPath $manifest $copy
    foreach($file in @('ContractCheck.psm1','verify-webauthnplugin-contract.ps1')){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) (Join-Path $t "scripts\$file")}
    & $verify|Out-Null;& $verify -Built Debug|Out-Null
    Assert-Rejected 'verifier: restored files' 'Unexpected file in obj*' {& $verify -Restored}
    Add-File (Join-Path $t 'artifacts\Debug\x.exe') $bad;Assert-Rejected 'verifier: built files' 'Prohibited WebAuthn*' {& $verify -Built Debug}
    $changes=[ordered]@{
        'build\AeDaeApp.vcxproj'=@('</Project>','<PropertyGroup><IncludePath>C:\other</IncludePath></PropertyGroup></Project>','Pinned build project can redirect*')
        'build\VaultStoreTests.vcxproj'=@('</Project>',' </Project>','Pinned build file changed*')
        'reports\webauthnplugin-abi-manifest.json'=@('"webauthn.h": "','"webauthn.h": "0','webauthn.h hash mismatch*')
        'src\Common\Identifiers.h'=@('0xc962d69e','0xc962d69f','Pinned build file changed*')
        'src\App.UI\main.cpp'=@('// clean',$bad,'Prohibited WebAuthn*')
    }
    foreach($change in $changes.GetEnumerator()){
        $path=Join-Path $t $change.Key;$text=[IO.File]::ReadAllText($path);$new=$text.Replace($change.Value[0],$change.Value[1]);if($new -ceq $text){throw "Fixture did not change: $path"}
        [IO.File]::WriteAllText($path,$new);Assert-Rejected "verifier: $($change.Key)" $change.Value[2] {& $verify};[IO.File]::WriteAllText($path,$text)
    }
    # Each header hides the reviewed value from the compiler but not from a text search, so only its hash gives it away.
    $path=Join-Path $t 'src\Common\Identifiers.h';$text=[IO.File]::ReadAllText($path).Replace("`r`n","`n");$real='inline constexpr CLSID kPluginClsid';$wrong="inline constexpr CLSID kPlugin\`nClsid = {};`n"
    foreach($case in @(@('split comment',"$wrong/\`n*`n$real","`n}`n","`n*\`n/`n}`n"),@('split name',"${wrong}namespace unused { $real","`n}`n","`n} }`n"),@('local type',"struct CLSID { unsigned long a; unsigned short b, c; unsigned char d[8]; constexpr operator ::CLSID() const { return {}; } };`n$real",'',''))){
        $new=$text.Replace($real,$case[1]);if($case[2]){$at=$new.LastIndexOf($case[2]);$new=$new.Substring(0,$at)+$case[3]}
        [IO.File]::WriteAllText($path,$new);Assert-Rejected "identifiers: $($case[0])" 'Pinned build file changed*' {& $verify}
    }
    [IO.File]::WriteAllText($path,$text);& $verify|Out-Null
    $text=[IO.File]::ReadAllText($copy);[IO.File]::WriteAllText($copy,$text.Replace('"clsid": "c962d69e','"clsid": "c962d69f'));Assert-Rejected 'verifier: manifest identifiers' 'kPluginClsid differs*' {& $verify}
}
Import-Module (Join-Path $PSScriptRoot 'ContractCheck.psm1') -Force
Invoke-AeDaeBuildFileCheck $root $manifest
Invoke-AeDaeSourceCheck $root
Write-Output 'WebAuthn contract guard negative tests passed'
