param([string]$Uninstaller, [string]$OutFile)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\winprobe.ps1"
[WinProbe]::Aware()
$p = Start-Process -FilePath $Uninstaller -PassThru
Start-Sleep -Seconds 2
$win = [WinProbe]::Windows($p.Id) | Select-Object -First 1
if (-not $win) { throw 'window not found' }
$scale = [WinProbe]::Width($win) / 600.0
[WinProbe]::Capture($win, $OutFile)
[WinProbe]::Click($win, [int](566 * $scale), [int](34 * $scale))
Start-Sleep -Milliseconds 300
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
Write-Host "captured scale=$scale"
