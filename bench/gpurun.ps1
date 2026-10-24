# One GPU test run: apply profile.json, run Superposition (silent) with HWiNFO logging, summarise
param([Parameter(Mandatory)][string]$Name, [int]$LoadSeconds = 105)
$sp = $PSScriptRoot
& C:\Tools\GpuTune\apply.ps1
"Profile: " + ((Get-Content C:\Tools\GpuTune\profile.json -Raw | ConvertFrom-Json).PSObject.Properties | Where-Object Name -match '^\d+$' | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', '
((& C:\Tools\GpuTune\od8.ps1 | Out-String) -split "`n") | Where-Object { $_ -match '^\s*(0|9|14|15|37) ' }
$bin = 'C:\Tools\Superposition Benchmark\bin'
$args = '-project_name "Superposition" -video_mode -1 -sound_app null -console_command "world_load superposition/superposition" -extern_plugin "GPUMonitor" -video_app direct3d11 -video_fullscreen 1 -video_width 3440 -video_height 1440 -shaders_quality 3 -textures_quality 2 -mode 0 -preset 0 -batch 1'
# PresentMon: skip 15 s idle + 20 s loading/ramp, then record a fixed 80 s window of every frame
$pmCsv = "$sp\pm_$Name.csv"; Remove-Item $pmCsv -ErrorAction SilentlyContinue
$pm = Start-Process -FilePath 'C:\Tools\PresentMon-2.6.0-x64.exe' -WindowStyle Hidden -PassThru -ArgumentList @(
    '--process_name', 'superposition.exe', '--output_file', "`"$pmCsv`"", '--v1_metrics', '--no_console_stats',
    '--stop_existing_session', '--delay', '35', '--timed', '80', '--terminate_after_timed')
$res = & "$sp\baseline.ps1" -Gpu -LoadSeconds $LoadSeconds -LoadExe "$bin\superposition.exe" -LoadArgs $args -OutCsv "$sp\gpu_$Name.csv" 2>&1 | Out-String -Width 200
$keep = 'exited by itself|^=== |GPU Temperature|Hot Spot|GPU Clock \(Eff|Total Graphics|GPU Memory Clock|GPU Utilization|GPU Fan  '
($res -split "`r?`n") | Where-Object { $_ -match $keep }
$log = (Get-Content "$env:USERPROFILE\Superposition\log.html" -Raw) -replace '<[^>]+>', "`n"
($log -split "`n") | Where-Object { $_ -match '(?i)score|fps|result|frames' } | Select-Object -Last 10
$r = Import-Csv "$sp\gpu_$Name.csv" | Where-Object Phase -eq 'load' | Select-Object -Skip 7
"Precise load Vcore: {0:N3} V" -f (($r.'GPU Core Voltage (VDDCR_GFX)' | ForEach-Object { [double]$_ } | Measure-Object -Average).Average)
if (-not $pm.HasExited) { Start-Sleep -Seconds 5; Stop-Process -Id $pm.Id -Force -ErrorAction SilentlyContinue }
if (Test-Path $pmCsv) {
    $ms = Import-Csv $pmCsv | ForEach-Object { [double]$_.MsBetweenPresents } | Where-Object { $_ -gt 0 } | Sort-Object
    $n = $ms.Count; $avgMs = ($ms | Measure-Object -Average).Average
    $p99 = $ms[[int][math]::Floor($n * 0.99) - 1]; $p999 = $ms[[int][math]::Floor($n * 0.999) - 1]
    "FPS: avg {0:N1}  |  1% low {1:N1}  |  0.1% low {2:N1}  |  frames {3}  ({4:N1} s captured)" -f (1000 / $avgMs), (1000 / $p99), (1000 / $p999), $n, (($ms | Measure-Object -Sum).Sum / 1000)
} else { 'PresentMon: no CSV written' }
"Driver recoveries (4101) in last 10 min: " + @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Display'; Id=4101; StartTime=(Get-Date).AddMinutes(-10)} -ErrorAction SilentlyContinue).Count

