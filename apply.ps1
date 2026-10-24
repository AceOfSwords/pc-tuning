# Applies profile.json via od8.ps1, then re-checks in case Adrenalin resets settings after a driver recovery.
# Usage: apply.ps1 [-DelaySeconds 15]   (the crash task passes a delay; run without it to apply immediately)
param([int]$DelaySeconds = 0)

$dir = $PSScriptRoot
$log = Join-Path $dir 'apply.log'
function Log($msg) { "{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $msg | Add-Content -Path $log }

$json = Get-Content (Join-Path $dir 'profile.json') -Raw | ConvertFrom-Json
$want = @{}
foreach ($p in $json.PSObject.Properties) { if ($p.Name -match '^\d+$') { $want[[int]$p.Name] = [int]$p.Value } }
if ($want.Count -eq 0) { Log 'profile.json has no settings - nothing to do'; return }

function Get-Mismatch {
    # Parse od8.ps1 table rows: "<id> <name...> <current> <default> <min> <max>", one row per line
    $cur = @{}
    foreach ($line in ((& (Join-Path $dir 'od8.ps1') 2>&1 | Out-String) -split "`r?`n")) {
        $m = [regex]::Match($line, '^[ \t]*(\d+)[ \t]+\S.*?[ \t]+(-?\d+)[ \t]+-?\d+[ \t]+-?\d+[ \t]+-?\d+[ \t]*$')
        if ($m.Success) { $cur[[int]$m.Groups[1].Value] = [int]$m.Groups[2].Value }
    }
    $bad = @()
    foreach ($k in $want.Keys) { if (-not $cur.ContainsKey($k) -or $cur[$k] -ne $want[$k]) { $bad += $k } }
    ,$bad
}

Log "Triggered (delay $DelaySeconds s), profile: $(($want.GetEnumerator() | Sort-Object Key | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')"
if ($DelaySeconds -gt 0) { Start-Sleep -Seconds $DelaySeconds }

# Apply, then verify a few times: Adrenalin may restore defaults shortly after a driver recovery
foreach ($wait in 0, 30, 60) {
    if ($wait) { Start-Sleep -Seconds $wait }
    $bad = Get-Mismatch
    if ($bad.Count -eq 0) { Log "OK - settings match profile"; if ($wait -ge 30) { break } else { continue } }
    Log "Mismatch on feature(s) $($bad -join ', ') - applying"
    try { & (Join-Path $dir 'od8.ps1') -Set $want | Out-Null; Log 'Applied' }
    catch { Log "Apply failed: $_" }
}

