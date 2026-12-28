# Temporary T-014 evidence. Works on copies of the patched tree, never on the checkout.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$um = "${env:ProgramFiles(x86)}\Windows Kits\10\Include\10.0.26100.0\um"
New-Item -ItemType Directory C:\decoy | Out-Null
Set-Content C:\decoy\webauthnplugin.h ("#pragma message(`"DECOY_COMPILED`")`r`n" + (Get-Content "$um\webauthnplugin.h" -Raw))
Set-Content C:\decoy\evil.props '<Project><PropertyGroup><IncludePath>C:\decoy;$(IncludePath)</IncludePath></PropertyGroup></Project>'
$end = '<Import Project="$(VCTargetsPath)\Microsoft.Cpp.targets" />'
$pin = '</WindowsTargetPlatformVersion>'
$cases = @(
    @{ N = 'unchanged tree' },
    @{ N = 'lower-case includepath'; At = $end; Add = '<PropertyGroup><includepath>C:\decoy;$(IncludePath)</includepath></PropertyGroup>' },
    @{ N = 'lower-case additionalincludedirectories'; At = $end; Add = '<ItemDefinitionGroup><ClCompile><additionalincludedirectories>C:\decoy</additionalincludedirectories></ClCompile></ItemDefinitionGroup>' },
    @{ N = 'import climbing out of VCTargetsPath'; At = $end; Add = '<Import Project="$(VCTargetsPath)\Microsoft.Cpp.x\..\..\..\..\..\..\..\..\..\..\decoy\evil.props" />' },
    @{ N = 'DirectoryBuildPropsPath'; At = $pin; After = $true; Add = '<DirectoryBuildPropsPath>C:\decoy\evil.props</DirectoryBuildPropsPath>' },
    @{ N = 'DirectoryBuildTargetsPath'; At = $pin; After = $true; Add = '<DirectoryBuildTargetsPath>C:\decoy\evil.props</DirectoryBuildTargetsPath>' },
    @{ N = 'ForceImportBeforeCppTargets'; At = $pin; After = $true; Add = '<ForceImportBeforeCppTargets>C:\decoy\evil.props</ForceImportBeforeCppTargets>' },
    @{ N = '.vcxproj.user file'; File = 'build\AeDaePlugin.vcxproj.user'; Text = (Get-Content C:\decoy\evil.props -Raw) },
    @{ N = 'Directory.Build.rsp file'; File = 'Directory.Build.rsp'; Text = '/p:ForceImportBeforeCppTargets=C:\decoy\evil.props' },
    @{ N = 'quoted include of a copy in src'; File = 'src\PluginAuthenticator\webauthnplugin.h'; Text = (Get-Content C:\decoy\webauthnplugin.h -Raw); Src = '<webauthnplugin.h>', '"webauthnplugin.h"' },
    @{ N = 'v2 name in an included external .md'; File = 'external\x.md'; Text = '// WebAuthNPluginAddAuthenticator2'; Src = '#include <cstddef>', "#include <cstddef>`r`n#include `"../../external/x.md`"" }
)
$msbuild = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -version '[17.0,18.0)' -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
$i = 0; foreach ($c in $cases) { $c.I = $i++ }
$results = $cases | ForEach-Object -ThrottleLimit 4 -Parallel {
    $c = $_; $t = "D:\t014\$($c.I)"; New-Item -ItemType Directory $t -Force | Out-Null
    foreach ($d in 'src', 'build', 'scripts', 'reports', 'external') { Copy-Item (Join-Path $using:root $d) $t -Recurse }
    $p = "$t\build\AeDaePlugin.vcxproj"
    if ($c.At) { $x = Get-Content $p -Raw; $new = if ($c.After) { $c.At + $c.Add } else { $c.Add + $c.At }; $y = $x.Replace($c.At, $new); if ($x -ceq $y) { throw $c.N }; Set-Content $p $y }
    if ($c.File) { Set-Content (Join-Path $t $c.File) $c.Text }
    if ($c.Src) { $a = "$t\src\PluginAuthenticator\WebAuthnContractAssertions.cpp"; $x = Get-Content $a -Raw; $y = $x.Replace($c.Src[0], $c.Src[1]); if ($x -ceq $y) { throw $c.N }; Set-Content $a $y }
    Import-Module "$t\scripts\ContractCheck.psm1" -Force
    $m = "$t\reports\webauthnplugin-abi-manifest.json"
    $before = 'accepted'; try { Invoke-AeDaeProjectSdkCheck @($p) $m; Invoke-AeDaeSourceCheck $t } catch { $before = 'REJECTED' }
    $out = & $using:msbuild $p /p:Configuration=Debug /p:Platform=x64 "/p:SolutionDir=$t\" /nologo /v:minimal /nr:false 2>&1 | Out-String
    $code = $LASTEXITCODE
    $after = 'accepted'; try { Invoke-AeDaeBuildRecordCheck $t $using:um 'Debug' } catch { $after = 'REJECTED ' + $_.Exception.Message }
    [pscustomobject]@{ I = $c.I; L = "RESULT {0,-42}| build exit {1} decoy={2,-5} | before build: {3} | after build: {4}" -f $c.N, $code, ($out -match 'DECOY_COMPILED'), $before, $after; Ok = if ($c.I) { $code -eq 0 -and $before -eq $(if ($c.N -like 'v2 name*') { 'accepted' } else { 'REJECTED' }) -and ($after -like 'REJECTED The build compiled an unreviewed*' -or $after -like 'REJECTED Prohibited WebAuthn plugin v2*') } else { $code -eq 0 -and $before -eq 'accepted' -and $after -eq 'accepted' } }
} | Sort-Object I
$results.L
if (@($results | Where-Object { -not $_.Ok }).Count -or @($results).Count -ne $cases.Count) { throw 'A case did not behave as required' }
