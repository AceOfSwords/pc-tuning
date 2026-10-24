# Registers the "re-apply GPU profile after driver crash" task for the current user.
# Run from an elevated PowerShell. Assumes the repo lives at C:\Tools\GpuTune (paths are hard-coded in the XML and VBS).
$xml = Get-Content "$PSScriptRoot\ReapplyAfterDriverCrash.xml" -Raw
$xml = $xml -replace '__USER__', "$env:USERDOMAIN\$env:USERNAME"
$tmp = Join-Path $env:TEMP 'gputune_task.xml'
[IO.File]::WriteAllText($tmp, $xml, [Text.Encoding]::Unicode)
schtasks /Create /TN "GpuTune\ReapplyAfterDriverCrash" /XML $tmp /F
Remove-Item $tmp
