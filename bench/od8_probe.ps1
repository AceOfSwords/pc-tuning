# Probe which adapter index / OD8 call variant works (read-only)
$src = Get-Content "$PSScriptRoot\od8.ps1" -Raw
$typeDef = [regex]::Match($src, '(?s)Add-Type -TypeDefinition @"(.*?)"@').Groups[1].Value
Add-Type -TypeDefinition $typeDef

$ctx = [IntPtr]::Zero
[void][ADL]::ADL2_Main_Control_Create([ADL]::Malloc, 1, [ref]$ctx)
$n = 0; [void][ADL]::ADL2_Adapter_NumberOfAdapters_Get($ctx, [ref]$n); "Adapters: $n"
for ($i = 0; $i -lt $n; $i++) {
    $a = 0; $s = 0; $e = 0; $v = 0
    [void][ADL]::ADL2_Adapter_Active_Get($ctx, $i, [ref]$a)
    $rc = [ADL]::ADL2_Overdrive_Caps($ctx, $i, [ref]$s, [ref]$e, [ref]$v)
    $caps = 0; $nf = 0; $p = [IntPtr]::Zero
    $x2 = [ADL]::ADL2_Overdrive8_Init_SettingX2_Get($ctx, $i, [ref]$caps, [ref]$nf, [ref]$p)
    $buf = [Runtime.InteropServices.Marshal]::AllocHGlobal(8 + 256 * 16)
    $legacy = foreach ($count in 73, 51, 37, 32) {
        for ($b = 0; $b -lt 8 + 256 * 16; $b += 4) { [Runtime.InteropServices.Marshal]::WriteInt32($buf, $b, 0) }
        [Runtime.InteropServices.Marshal]::WriteInt32($buf, 0, $count)
        $r = [ADL]::ADL2_Overdrive8_Init_Setting_Get($ctx, $i, $buf)
        "c$count=$r"
        if ($r -eq 0) { break }
    }
    "idx {0}: active={1} capsRc={2} supported={3} enabled={4} ver={5} | X2={6} (nf={7}) | legacy: {8}" -f $i, $a, $rc, $s, $e, $v, $x2, $nf, ($legacy -join ' ')
    [Runtime.InteropServices.Marshal]::FreeHGlobal($buf)
}
[void][ADL]::ADL2_Main_Control_Destroy($ctx)
