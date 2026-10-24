# AMD Overdrive8 read/write via ADL (atiadlxx.dll)
# Usage: od8.ps1                      -> read
#        od8.ps1 -Set @{37=1195; 9=-10} -> write the given feature IDs (others untouched), then read back
param([hashtable]$Set)
if (-not ('ADL' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class ADL {
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    public delegate IntPtr MallocCb(int size);
    public static MallocCb Malloc = (size) => Marshal.AllocCoTaskMem(size);

    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Main_Control_Create(MallocCb cb, int enumConnected, out IntPtr ctx);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Main_Control_Destroy(IntPtr ctx);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Adapter_NumberOfAdapters_Get(IntPtr ctx, out int n);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Adapter_Active_Get(IntPtr ctx, int idx, out int active);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Overdrive_Caps(IntPtr ctx, int idx, out int supported, out int enabled, out int version);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Overdrive8_Init_SettingX2_Get(IntPtr ctx, int idx, out int caps, out int numFeatures, out IntPtr list);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Overdrive8_Current_SettingX2_Get(IntPtr ctx, int idx, out int numFeatures, out IntPtr list);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Overdrive8_Init_Setting_Get(IntPtr ctx, int idx, IntPtr initSetting);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Overdrive8_Current_Setting_Get(IntPtr ctx, int idx, IntPtr curSetting);
    [DllImport("atiadlxx.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern int ADL2_Overdrive8_Setting_Set(IntPtr ctx, int idx, IntPtr setSetting, IntPtr curSetting);
}
"@
}

$names = @{
    0='GPU max clock (MHz)'; 1='GPU min clock (MHz)'; 2='GFXCLK_FREQ3'; 37='GPU voltage (mV)'; 3='GFXCLK_FMIN (MHz)'; 4='GFXCLK_FMAX (MHz)';
    5='GFXCLK_VOLTAGE1'; 6='GFXCLK_VOLTAGE2'; 7='GFXCLK_VOLTAGE3 (mV)'; 8='UCLK_FMAX (VRAM MHz)'; 9='POWER_PERCENTAGE (%)';
    10='FAN_MIN_SPEED'; 11='FAN_ACOUSTIC_LIMIT'; 12='FAN_TARGET_TEMP'; 13='OPERATING_TEMP_MAX'; 14='AC_TIMING (Fast Timing)';
    15='FAN_ZERORPM_CONTROL'; 16='AUTO_UV_ENGINE'; 17='AUTO_OC_ENGINE'; 18='AUTO_OC_MEMORY';
    19='FAN_CURVE_TEMP_1'; 20='FAN_CURVE_SPEED_1'; 21='FAN_CURVE_TEMP_2'; 22='FAN_CURVE_SPEED_2'; 23='FAN_CURVE_TEMP_3'; 24='FAN_CURVE_SPEED_3';
    25='FAN_CURVE_TEMP_4'; 26='FAN_CURVE_SPEED_4'; 27='FAN_CURVE_TEMP_5'; 28='FAN_CURVE_SPEED_5'
}

$ctx = [IntPtr]::Zero
$r = [ADL]::ADL2_Main_Control_Create([ADL]::Malloc, 1, [ref]$ctx); if ($r -ne 0) { throw "ADL init failed: $r" }
try {
    $n = 0; [void][ADL]::ADL2_Adapter_NumberOfAdapters_Get($ctx, [ref]$n)
    $idx = -1
    for ($i = 0; $i -lt $n; $i++) {
        $a = 0; $s = 0; $e = 0; $v = 0
        [void][ADL]::ADL2_Adapter_Active_Get($ctx, $i, [ref]$a)
        if ($a -and [ADL]::ADL2_Overdrive_Caps($ctx, $i, [ref]$s, [ref]$e, [ref]$v) -eq 0 -and $v -eq 8) { $idx = $i; break }
    }
    if ($idx -lt 0) { throw "No active OD8 adapter found ($n adapters)" }
    "Adapter index: $idx (Overdrive version 8)"

    # Legacy fixed-size structs (X2 variants return ADL_ERR_NULL_POINTER on this driver)
    # ADLOD8InitSetting    = { int count; int caps; ADLOD8SingleInitSetting table[count]; }  (entry = 16 bytes)
    # ADLOD8CurrentSetting = { int count; int table[count]; }
    $OD8_COUNT = 73
    $pInitBuf = [Runtime.InteropServices.Marshal]::AllocHGlobal(8 + $OD8_COUNT * 16)
    $pCurBuf  = [Runtime.InteropServices.Marshal]::AllocHGlobal(4 + $OD8_COUNT * 4)
    [Runtime.InteropServices.Marshal]::WriteInt32($pInitBuf, 0, $OD8_COUNT)
    [Runtime.InteropServices.Marshal]::WriteInt32($pCurBuf, 0, $OD8_COUNT)
    $r = [ADL]::ADL2_Overdrive8_Init_Setting_Get($ctx, $idx, $pInitBuf); if ($r -ne 0) { throw "Init_Setting_Get failed: $r" }
    $r = [ADL]::ADL2_Overdrive8_Current_Setting_Get($ctx, $idx, $pCurBuf); if ($r -ne 0) { throw "Current_Setting_Get failed: $r" }
    if ($Set) {
        # Validate against driver-reported ranges before writing
        foreach ($k in $Set.Keys) {
            $e = [IntPtr]::Add($pInitBuf, 8 + [int]$k * 16)
            $mn = [Runtime.InteropServices.Marshal]::ReadInt32($e, 4); $mx = [Runtime.InteropServices.Marshal]::ReadInt32($e, 8)
            if ([int]$Set[$k] -lt $mn -or [int]$Set[$k] -gt $mx) { throw "Feature $k value $($Set[$k]) outside range $mn..$mx - nothing written" }
        }
        # ADLOD8SetSetting = { int count; ADLOD8SingleSetSetting table[count]; }, entry = { int value; int requested; int reset; }
        $pSet = [Runtime.InteropServices.Marshal]::AllocHGlobal(4 + $OD8_COUNT * 12)
        [Runtime.InteropServices.Marshal]::WriteInt32($pSet, 0, $OD8_COUNT)
        for ($f = 0; $f -lt $OD8_COUNT; $f++) {
            $e = [IntPtr]::Add($pSet, 4 + $f * 12)
            $cur = [Runtime.InteropServices.Marshal]::ReadInt32($pCurBuf, 4 + $f * 4)
            $req = 0
            if ($Set.ContainsKey($f)) { $cur = [int]$Set[$f]; $req = 1 }
            [Runtime.InteropServices.Marshal]::WriteInt32($e, 0, $cur)
            [Runtime.InteropServices.Marshal]::WriteInt32($e, 4, $req)
            [Runtime.InteropServices.Marshal]::WriteInt32($e, 8, 0)
        }
        $r = [ADL]::ADL2_Overdrive8_Setting_Set($ctx, $idx, $pSet, $pCurBuf)
        [Runtime.InteropServices.Marshal]::FreeHGlobal($pSet)
        "Setting_Set result: $r  (requested: $(($Set.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', '))"
        if ($r -ne 0) { throw "Setting_Set failed: $r" }
        [Runtime.InteropServices.Marshal]::WriteInt32($pCurBuf, 0, $OD8_COUNT)
        $r = [ADL]::ADL2_Overdrive8_Current_Setting_Get($ctx, $idx, $pCurBuf); if ($r -ne 0) { throw "Re-read failed: $r" }
    }
    $caps = [Runtime.InteropServices.Marshal]::ReadInt32($pInitBuf, 4)
    $nf = $OD8_COUNT; $nc = $OD8_COUNT
    $pInit = [IntPtr]::Add($pInitBuf, 8); $pCur = [IntPtr]::Add($pCurBuf, 4)
    "Capabilities mask: 0x{0:X8}   features: {1}" -f $caps, $nf

    $rows = for ($f = 0; $f -lt $nf; $f++) {
        $base = [IntPtr]::Add($pInit, $f * 16)
        $id = [Runtime.InteropServices.Marshal]::ReadInt32($base, 0)
        # ADLOD8SingleInitSetting = { int featureID; int minValue; int maxValue; int defaultValue; }
        $min = [Runtime.InteropServices.Marshal]::ReadInt32($base, 4)
        $max = [Runtime.InteropServices.Marshal]::ReadInt32($base, 8)
        $def = [Runtime.InteropServices.Marshal]::ReadInt32($base, 12)
        $cur = if ($f -lt $nc) { [Runtime.InteropServices.Marshal]::ReadInt32($pCur, $f * 4) } else { $null }
        $supported = (($caps -shr $f) -band 1) -eq 1
        if ($min -ne 0 -or $max -ne 0 -or $def -ne 0 -or $cur) {
            [pscustomobject]@{ ID = $f; Feature = $(if ($names.ContainsKey($f)) { $names[$f] } else { "feature_$f" }); Current = $cur; Default = $def; Min = $min; Max = $max }
        }
    }
    $rows | Format-Table -AutoSize | Out-String -Width 200
    [Runtime.InteropServices.Marshal]::FreeHGlobal($pInitBuf); [Runtime.InteropServices.Marshal]::FreeHGlobal($pCurBuf)
}
finally { [void][ADL]::ADL2_Main_Control_Destroy($ctx) }
