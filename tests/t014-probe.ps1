# Temporary T-014 review probe. It never edits the repository; every fixture lives under the temp folder.
param([switch]$GuardOnly)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$module = Join-Path $root 'scripts/ContractCheck.psm1'
$manifest = Join-Path $root 'reports/webauthnplugin-abi-manifest.json'
Import-Module $module -Force
$work = Join-Path ([IO.Path]::GetTempPath()) ('t014-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $work | Out-Null
$decoy = Join-Path $work 'decoy'
New-Item -ItemType Directory $decoy | Out-Null
Set-Content (Join-Path $decoy 'webauthnplugin.h') '#pragma message("DECOY_COMPILED")'
Set-Content (Join-Path $decoy 'force.h') '#pragma message("DECOY_COMPILED")'
Set-Content (Join-Path $decoy 'evil.props') "<Project><PropertyGroup><IncludePath>$decoy;`$(IncludePath)</IncludePath></PropertyGroup></Project>"
$evil = Join-Path $decoy 'evil.props'
$evilNoDrive = $evil -replace '^[A-Za-z]:', ''
$up = '\..' * 14
$pin = '<WindowsTargetPlatformVersion>10.0.26100.0</WindowsTargetPlatformVersion>'
$inc = "$decoy;`$(IncludePath)"
# G = in the Globals property group, L = just before Microsoft.Cpp.targets, F = extra files next to the project
$cases = [ordered]@{
    'control: clean project'                    = @{ G = $pin }
    'control: IncludePath (exact case)'         = @{ G = $pin; L = "<PropertyGroup><IncludePath>$inc</IncludePath></PropertyGroup>" }
    'lower-case second SDK pin'                 = @{ G = "$pin<windowstargetplatformversion>10.0.1.0</windowstargetplatformversion>" }
    'lower-case includepath'                    = @{ G = $pin; L = "<PropertyGroup><includepath>$inc</includepath></PropertyGroup>" }
    'lower-case additionalincludedirectories'   = @{ G = $pin; L = "<ItemDefinitionGroup><ClCompile><additionalincludedirectories>$decoy</additionalincludedirectories></ClCompile></ItemDefinitionGroup>" }
    'pin only inside a target that never runs'  = @{ G = ''; L = "<Target Name=`"Never`"><PropertyGroup>$pin</PropertyGroup></Target>" }
    'pin only in Choose/Otherwise'              = @{ G = ''; L = "<Choose><When Condition=`"true`"/><Otherwise><PropertyGroup>$pin</PropertyGroup></Otherwise></Choose>" }
    'import path climbs out of VCTargetsPath'   = @{ G = $pin; L = "<Import Project=`"`$(VCTargetsPath)\Microsoft.Cpp.x$up$evilNoDrive`" />" }
    'DirectoryBuildPropsPath property'          = @{ G = "$pin<DirectoryBuildPropsPath>$evil</DirectoryBuildPropsPath>" }
    'DirectoryBuildTargetsPath property'        = @{ G = "$pin<DirectoryBuildTargetsPath>$evil</DirectoryBuildTargetsPath>" }
    'ForceImportBeforeCppTargets property'      = @{ G = "$pin<ForceImportBeforeCppTargets>$evil</ForceImportBeforeCppTargets>" }
    'ForcedIncludeFiles metadata'               = @{ G = $pin; L = "<ItemDefinitionGroup><ClCompile><ForcedIncludeFiles>$(Join-Path $decoy 'force.h')</ForcedIncludeFiles></ClCompile></ItemDefinitionGroup>" }
    'WindowsSDK_IncludePath property'           = @{ G = "$pin<WindowsSDK_IncludePath>$decoy</WindowsSDK_IncludePath>" }
    '.vcxproj.user file'                        = @{ G = $pin; F = @{ 'Fixture.vcxproj.user' = (Get-Content $evil -Raw) } }
    'Directory.Build.rsp file'                  = @{ G = $pin; F = @{ 'Directory.Build.rsp' = "/p:ForceImportBeforeCppTargets=$evil" } }
}
$n = 0
$list = foreach ($c in $cases.GetEnumerator()) {
    $n++; $dir = Join-Path $work "case$n"; New-Item -ItemType Directory $dir | Out-Null
    $project = Join-Path $dir 'Fixture.vcxproj'
    Set-Content $project @"
<Project DefaultTargets="Build" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
<ItemGroup Label="ProjectConfigurations"><ProjectConfiguration Include="Release|x64"><Configuration>Release</Configuration><Platform>x64</Platform></ProjectConfiguration></ItemGroup>
<PropertyGroup Label="Globals"><ProjectGuid>{1F8D9D4B-15E2-4A3B-A749-20CE89EDE4A9}</ProjectGuid>$($c.Value.G)</PropertyGroup>
<Import Project="`$(VCTargetsPath)\Microsoft.Cpp.Default.props" />
<PropertyGroup Label="Configuration"><ConfigurationType>StaticLibrary</ConfigurationType><PlatformToolset>v143</PlatformToolset></PropertyGroup>
<Import Project="`$(VCTargetsPath)\Microsoft.Cpp.props" />
$($c.Value.L)
<ItemGroup><ClCompile Include="a.cpp" /></ItemGroup>
<Import Project="`$(VCTargetsPath)\Microsoft.Cpp.targets" />
</Project>
"@
    Set-Content (Join-Path $dir 'a.cpp') "#include <windows.h>`n#include <webauthn.h>`n#include <webauthnplugin.h>`nint x;"
    if ($c.Value.F) { foreach ($f in $c.Value.F.GetEnumerator()) { Set-Content (Join-Path $dir $f.Key) $f.Value } }
    $why = $null; try { Invoke-AeDaeProjectSdkCheck @($project) $manifest } catch { $why = $_.Exception.Message }
    [pscustomobject]@{ N = $n; Case = $c.Key; Dir = $dir; Guard = if ($why) { 'REJECTED' } else { 'accepted' }; Compiler = '-'; Sdk = '-' }
}
if (-not $GuardOnly) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $msbuild = & $vswhere -latest -products * -version '[17.0,18.0)' -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
    $list = $list | ForEach-Object -ThrottleLimit 4 -Parallel {
        $r = $_; Set-Location $r.Dir
        $out = & $using:msbuild Fixture.vcxproj /p:Configuration=Release /p:Platform=x64 /nologo /v:minimal /nr:false 2>&1 | Out-String
        $code = $LASTEXITCODE
        $r.Compiler = if ($out -match 'DECOY_COMPILED') { "DECOY header used (exit $code)" } else { "no decoy (exit $code)" }
        $r.Sdk = (& $using:msbuild Fixture.vcxproj /p:Configuration=Release /p:Platform=x64 /nologo '-getProperty:WindowsTargetPlatformVersion' 2>&1 | Out-String).Trim()
        if ($code -ne 0) { $r.Compiler += ' ' + (($out -split "`n" | Select-String 'error' | Select-Object -First 1) -replace '\s+', ' ') }
        $r
    } | Sort-Object N
}
$list | ForEach-Object { "{0,-9}| {1,-42}| sdk {2} | {3}" -f $_.Guard, $_.Case, $_.Sdk, $_.Compiler }

'--- source scan'
$bad = 'auto p = GetProcAddress(m, "WebAuthNPluginAddAuthenticator2");'
$places = 'src/a.cpp', 'src/a.md', 'a.cpp', 'external/a.cpp', 'packaging/a.cpp', 'scripts/a.cpp', 'newdir/a.cpp', 'build/a.md', 'tests/a.ps1', 'newdir/a.vcxproj'
foreach ($p in $places) {
    $fx = Join-Path $work ('s-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory (Join-Path $fx 'src') | Out-Null
    $file = Join-Path $fx $p; New-Item -ItemType Directory (Split-Path $file) -Force | Out-Null; Set-Content $file $bad
    $why = $null; try { Invoke-AeDaeSourceCheck $fx } catch { $why = $_.Exception.Message }
    "{0,-9}| {1}" -f $(if ($why) { 'REJECTED' } else { 'accepted' }), $p
}
$fx = Join-Path $work 'shadow'; New-Item -ItemType Directory (Join-Path $fx 'src') | Out-Null
Set-Content (Join-Path $fx 'src/webauthnplugin.h') '#pragma once'
$why = $null; try { Invoke-AeDaeSourceCheck $fx } catch { $why = $_.Exception.Message }
"{0,-9}| repository copy of webauthnplugin.h in src" -f $(if ($why) { 'REJECTED' } else { 'accepted' })
Remove-Item $work -Recurse -Force
