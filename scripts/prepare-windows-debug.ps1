$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false
[Console]::OutputEncoding = $utf8
$OutputEncoding = $utf8
$projectRoot = Split-Path $PSScriptRoot -Parent
$executable = Join-Path $projectRoot 'build\windows\x64\runner\Debug\smplayer_flutter.exe'
$players = @(Get-Process -Name smplayer_flutter -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq $executable })
foreach ($player in $players) {
    Write-Host "Stopping previous project Debug player (PID $($player.Id)) before rebuilding."
    Stop-Process -InputObject $player -Force
    $player.WaitForExit()
}

$env:PUB_HOSTED_URL = & (Join-Path $PSScriptRoot 'resolve-pub-host.ps1') (Join-Path $projectRoot 'pubspec.lock')
& (Join-Path $PSScriptRoot 'prepare-windows-build-logger.ps1')
$flutter = (Get-Command flutter.bat -ErrorAction Stop).Source
& $flutter --no-version-check pub get --enforce-lockfile
exit $LASTEXITCODE
