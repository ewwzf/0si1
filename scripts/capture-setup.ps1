param([string]$Setup, [string]$OutFile)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\winprobe.ps1"
[WinProbe]::Aware()
$p = Start-Process -FilePath $Setup -PassThru
Start-Sleep -Seconds 2
$main = ([WinProbe]::Windows($p.Id) | Select-Object -First 1)
$scale = [WinProbe]::Width($main) / 1080.0
[WinProbe]::Capture($main, $OutFile)
[WinProbe]::Click($main, [int](1048 * $scale), [int](26 * $scale))
Start-Sleep -Milliseconds 300
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
Write-Host "captured scale=$scale"
