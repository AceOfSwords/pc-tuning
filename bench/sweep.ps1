# Clock-cap sweep: for each max clock, set profile, run gpurun, then tabulate power/clock/FPS/temps
param([int[]]$Caps = @(2629, 2300, 2100, 1900, 1700), [int]$Voltage = 1150, [int]$Power = 0, [string]$Tag = 'sweep')
$sp = $PSScriptRoot
$prof = 'C:\Tools\GpuTune\profile.json'
$origProfile = Get-Content $prof -Raw   # restored after the sweep
$summary = foreach ($cap in $Caps) {
    $j = [ordered]@{ '_comment' = 'Desired GPU tuning. Keys are ADL Overdrive8 feature IDs (see od8.ps1). Edit values, then run apply.ps1.'
                     '0' = $cap; '9' = $Power; '14' = 0; '15' = 0; '37' = $Voltage }
    $j | ConvertTo-Json | Set-Content $prof -Encoding utf8
    $name = "${Tag}_$cap"
    Write-Host "##### $name  (cap $cap MHz, $Voltage mV, power $Power%)"
    $out = & "$sp\gpurun.ps1" -Name $name | Out-String
    ($out -split "`r?`n") | Where-Object { $_ -match '^FPS|recoveries|PresentMon' } | ForEach-Object { Write-Host $_ }
    $r = Import-Csv "$sp\gpu_$name.csv" | Where-Object Phase -eq 'load' | Select-Object -Skip 7
    function Avg($col) { ($r.$col | ForEach-Object { [double]$_ } | Measure-Object -Average).Average }
    $fps = [regex]::Match($out, 'FPS: avg ([\d\.]+)\s+\|\s+1% low ([\d\.]+)')
    [pscustomobject]@{
        Cap      = $cap
        ClockMHz = [int](Avg 'GPU Clock (Effective)')
        Vcore    = [math]::Round((Avg 'GPU Core Voltage (VDDCR_GFX)'), 3)
        TGP_W    = [math]::Round((Avg 'Total Graphics Power (TGP)'), 1)
        FPS      = if ($fps.Success) { [double]$fps.Groups[1].Value } else { $null }
        Low1     = if ($fps.Success) { [double]$fps.Groups[2].Value } else { $null }
        Edge     = [math]::Round((Avg 'GPU Temperature'), 1)
        Hotspot  = [math]::Round((Avg 'GPU Hot Spot Temperature'), 1)
        FanRPM   = [int](Avg 'GPU Fan')
    }
    Start-Sleep -Seconds 20
}
$base = $summary[0]
"`n===== SUMMARY (relative to first row) ====="
$summary | Select-Object Cap, ClockMHz,
    @{n='Clock%'; e={ [math]::Round(100 * $_.ClockMHz / $base.ClockMHz, 1) }}, Vcore, TGP_W,
    @{n='Power%'; e={ [math]::Round(100 * $_.TGP_W / $base.TGP_W, 1) }}, FPS,
    @{n='FPS%'; e={ if ($_.FPS) { [math]::Round(100 * $_.FPS / $base.FPS, 1) } }},
    @{n='FPS/W'; e={ if ($_.FPS) { [math]::Round($_.FPS / $_.TGP_W, 3) } }}, Low1, Edge, Hotspot, FanRPM |
    Format-Table -AutoSize | Out-String -Width 250
$summary | Export-Csv -NoTypeInformation "$sp\${Tag}_summary.csv"
Set-Content $prof $origProfile -Encoding utf8 -NoNewline
& C:\Tools\GpuTune\apply.ps1
Write-Host "Restored original profile.json and re-applied it."
