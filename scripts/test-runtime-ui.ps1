param(
  [string]$Setup,
  [string]$OutDir
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\winprobe.ps1"
[WinProbe]::Aware()

$p = Start-Process -FilePath $Setup -PassThru
Start-Sleep -Seconds 2
$wins = [WinProbe]::Windows($p.Id)
$main = $wins | Select-Object -First 1
$scale = [WinProbe]::Width($main) / 1080.0
Write-Host "main=$main scale=$scale title=$([WinProbe]::Title($main))"

[WinProbe]::Click($main, [int](300 * $scale), [int](620 * $scale))
Start-Sleep -Milliseconds 900
$wins2 = [WinProbe]::Windows($p.Id)
foreach ($x in $wins2) { Write-Host "win $x : $([WinProbe]::Title($x))" }
$dlg = $wins2 | Where-Object { $_ -ne $main } | Select-Object -First 1
if ($dlg) {
  [WinProbe]::Capture($dlg, (Join-Path $OutDir 'license-dialog.png'))
  [WinProbe]::PostMessage($dlg, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
}
Start-Sleep -Milliseconds 500
[WinProbe]::Capture($main, (Join-Path $OutDir 'runtime-welcome.png'))

[WinProbe]::Click($main, [int](72 * $scale), [int](620 * $scale))
Start-Sleep -Milliseconds 300
[WinProbe]::Click($main, [int](540 * $scale), [int](432 * $scale))
Start-Sleep -Seconds 3
[WinProbe]::Capture($main, (Join-Path $OutDir 'runtime-finish.png'))
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue

# expanded state
$p2 = Start-Process -FilePath $Setup -PassThru
Start-Sleep -Seconds 2
$main2 = ([WinProbe]::Windows($p2.Id) | Select-Object -First 1)
$scale2 = [WinProbe]::Width($main2) / 1080.0
[WinProbe]::Click($main2, [int](950 * $scale2), [int](620 * $scale2))
Start-Sleep -Milliseconds 700
[WinProbe]::Capture($main2, (Join-Path $OutDir 'runtime-expanded.png'))
Stop-Process -Id $p2.Id -Force -ErrorAction SilentlyContinue
Write-Host 'done'
