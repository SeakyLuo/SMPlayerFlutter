$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$buildRoot = Join-Path $projectRoot 'build\windows'
$source = Join-Path $PSScriptRoot 'WindowsBuildLogger.cs'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$lookup = New-Object System.Diagnostics.ProcessStartInfo
$lookup.FileName = $vswhere
$lookup.Arguments = '-latest -products * -requires Microsoft.VisualStudio.Component.VC.CMake.Project -property installationPath'
$lookup.UseShellExecute = $false
$lookup.RedirectStandardOutput = $true
$process = [System.Diagnostics.Process]::Start($lookup)
$visualStudio = $process.StandardOutput.ReadToEnd().Trim()
$process.WaitForExit()
if ($process.ExitCode -ne 0 -or !$visualStudio) {
    throw 'Could not locate MSBuild and CMake in Visual Studio.'
}
$msbuild = Join-Path $visualStudio 'MSBuild\Current\Bin'
$loggerName = 'SMPlayerBuildLogger-' + (Get-FileHash -LiteralPath $source).Hash + '.dll'
$logger = Join-Path $buildRoot $loggerName
New-Item -ItemType Directory -Path $buildRoot -Force | Out-Null
if (!(Test-Path -LiteralPath $logger)) {
    Add-Type -Path $source -OutputAssembly $logger -ReferencedAssemblies @(
        (Join-Path $msbuild 'Microsoft.Build.Framework.dll'),
        (Join-Path $msbuild 'Microsoft.Build.dll')
    )
}

$projectResponse = Join-Path $projectRoot 'Directory.Build.rsp'
@(
    "@`"$projectResponse`""
    '-noLogo'
    '-noConsoleLogger'
    "-logger:WindowsBuildLogger,`"$logger`""
) | Set-Content -LiteralPath (Join-Path $buildRoot 'Directory.Build.rsp') -Encoding UTF8
