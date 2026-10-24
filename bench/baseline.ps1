param([int]$LoadSeconds = 90, [int]$Interval = 3, [int]$IdleSeconds = 15, [string]$OutCsv, [string]$Prime95,
      [string]$LoadExe, [string]$LoadArgs, [switch]$Gpu)

Add-Type -TypeDefinition @"
using System;
using System.Threading;
public static class Burner {
    public static volatile bool Stop;
    public static double Sink;
    public static void Start(int threads) {
        Stop = false;
        for (int t = 0; t < threads; t++) {
            var th = new Thread(() => {
                double a = 1.0001, b = 0.9999, c = 0.5, d = 1.5;
                while (!Stop) {
                    for (int i = 0; i < 1000000; i++) {
                        a = a * b + c; b = b * c + d; c = Math.Sqrt(a * a + 1.0); d = d * 0.999999 + 0.000001;
                    }
                    Sink += a + b + c + d;
                }
            });
            th.IsBackground = true; th.Priority = ThreadPriority.BelowNormal; th.Start();
        }
    }
}
"@

function Read-Sensors {
    $p = Get-ItemProperty 'HKCU:\Software\HWiNFO64\VSB'
    $h = [ordered]@{}
    foreach ($prop in $p.PSObject.Properties) {
        if ($prop.Name -match '^Label(\d+)$') {
            $i = $Matches[1]
            $sensor = $p."Sensor$i"
            $label = $prop.Value
            if ($sensor -match 'ITE') { $label = if ($p."Value$i" -match 'RPM') { "Fan $label" } else { "Board $label" } }
            $raw = $p."ValueRaw$i"
            if ($null -eq $raw) { $raw = ($p."Value$i" -replace '[^\d\.\-]', '') }
            $h[$label] = $raw
        }
    }
    $h
}

$want = 'CPU (Tctl/Tdie)','CPU CCD1 (Tdie)','Average Effective Clock','CPU Package Power','CPU PPT','CPU Core Voltage (SVI2 TFN)',
        'CPU TDC','CPU EDC','CPU PPT Limit','CPU TDC Limit','CPU EDC Limit','Thermal Limit','Power Reporting Deviation (Accuracy)',
        'Thermal Throttling (HTC)','Board CPU','Board VRM MOS','Board PCIEX16','Board System2','Fan CPU','Fan System 1','Total CPU Usage'
if ($Gpu) {
    $want = 'GPU Temperature','GPU Hot Spot Temperature','GPU Memory Junction Temperature','GPU VR VDDC Temperature',
            'GPU Clock','GPU Clock (Effective)','GPU Memory Clock','GPU Core Voltage (VDDCR_GFX)','GPU Core Current (VDDCR_GFX)',
            'Total Graphics Power (TGP)','GPU PPT','GPU PPT Limit','GPU Core Power (VDDCR_GFX)','GPU Utilization','GPU Memory Controller Utilization',
            'GPU Fan','GPU Fan PWM','CPU (Tctl/Tdie)','Total CPU Usage','Board PCIEX16','Fan System 1','Fan CPU'
}

$rows = New-Object System.Collections.Generic.List[object]
$t0 = Get-Date
function Sample($phase) {
    $s = Read-Sensors
    $o = [ordered]@{ T = [int]((Get-Date) - $t0).TotalSeconds; Phase = $phase }
    foreach ($w in $want) { $o[$w] = $s[$w] }
    $clocks = 0..7 | ForEach-Object { $s["Core $_ Clock (perf #*)"] }
    $o['MaxCoreClock'] = ($s.Keys | Where-Object { $_ -match '^Core \d Clock' } | ForEach-Object { [double]$s[$_] } | Measure-Object -Maximum).Maximum
    $rows.Add([pscustomobject]$o)
    [pscustomobject]$o | Export-Csv -NoTypeInformation -Append -Path "$OutCsv.partial"
}

for ($i = 0; $i -lt $IdleSeconds / $Interval; $i++) { Sample 'idle-pre'; Start-Sleep -Seconds $Interval }
if ($LoadExe) {
    $sp = @{ FilePath = $LoadExe; WorkingDirectory = (Split-Path $LoadExe); PassThru = $true }
    if ($LoadArgs) { $sp.ArgumentList = $LoadArgs }
    $proc = Start-Process @sp
}
elseif ($Prime95) { $proc = Start-Process -FilePath $Prime95 -ArgumentList '-t' -WorkingDirectory (Split-Path $Prime95) -PassThru }
else { [Burner]::Start([Environment]::ProcessorCount) }
$end = (Get-Date).AddSeconds($LoadSeconds)
while ((Get-Date) -lt $end) { Sample 'load'; Start-Sleep -Seconds $Interval; if ($proc -and $proc.HasExited) { "Load process exited by itself after $([int]((Get-Date) - $t0).TotalSeconds - $IdleSeconds) s"; break } }
if ($LoadExe -or $Prime95) {
    Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    if ($LoadExe) { Get-Process | Where-Object { $_.Path -and $_.Path -like "$(Split-Path $LoadExe -Parent | Split-Path -Parent)*" } | Stop-Process -Force -ErrorAction SilentlyContinue }
} else { [Burner]::Stop = $true }
for ($i = 0; $i -lt $IdleSeconds / $Interval; $i++) { Sample 'cooldown'; Start-Sleep -Seconds $Interval }

$rows | Export-Csv -NoTypeInformation -Path $OutCsv
"CSV: $OutCsv"
"Columns present: " + (($want | Where-Object { $null -ne $rows[0].$_ }) -join ', ')
"Columns missing: " + (($want | Where-Object { $null -eq $rows[0].$_ }) -join ', ')

foreach ($ph in 'idle-pre', 'load', 'cooldown') {
    $set = $rows | Where-Object Phase -eq $ph
    if ($ph -eq 'load') { $set = $set | Select-Object -Skip ([int](20 / $Interval)) }  # steady state after 20 s
    "`n=== $ph (n=$(@($set).Count)) ==="
    foreach ($c in @($want + 'MaxCoreClock')) {
        $vals = $set | ForEach-Object { $_.$c } | Where-Object { $_ -ne $null -and $_ -ne '' -and $_ -match '^-?[\d\.]+$' } | ForEach-Object { [double]$_ }
        if ($vals) { $m = $vals | Measure-Object -Average -Minimum -Maximum; "{0,-38} avg {1,9:N1}  min {2,9:N1}  max {3,9:N1}" -f $c, $m.Average, $m.Minimum, $m.Maximum }
        else { $v = ($set | ForEach-Object { $_.$c } | Select-Object -Unique) -join '/'; if ($v) { "{0,-38} {1}" -f $c, $v } }
    }
}

