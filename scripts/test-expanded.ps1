param([string]$Setup, [string]$OutFile)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\winprobe.ps1"
[WinProbe]::Aware()
$p = Start-Process -FilePath $Setup -PassThru
Start-Sleep -Seconds 2
$main = ([WinProbe]::Windows($p.Id) | Select-Object -First 1)
$scale = [WinProbe]::Width($main) / 1080.0
$h0 = 0; $r0 = New-Object WinProbe+RECT
[WinProbe]::GetWindowRect($main, [ref]$r0) | Out-Null
Write-Host ("before={0}x{1} scale={2} title={3}" -f ($r0.Right-$r0.Left), ($r0.Bottom-$r0.Top), $scale, [WinProbe]::Title($main))
[WinProbe]::Click($main, [int](1015 * $scale), [int](616 * $scale))
Start-Sleep -Milliseconds 900
$r1 = New-Object WinProbe+RECT
[WinProbe]::GetWindowRect($main, [ref]$r1) | Out-Null
Write-Host ("after={0}x{1}" -f ($r1.Right-$r1.Left), ($r1.Bottom-$r1.Top))
[WinProbe]::Capture($main, $OutFile)
[WinProbe]::Click($main, [int](1048 * $scale), [int](26 * $scale))
Start-Sleep -Milliseconds 300
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
