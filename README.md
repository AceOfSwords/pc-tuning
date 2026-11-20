# pc-tuning

CPU and GPU tuning for one Windows desktop: the measurements, the decisions behind them, and the tooling that keeps the GPU profile applied.
Written so a future agent or human can pick up where this left off without redoing the experiments.

**Owner's priorities:** cool and quiet first, then performance. Games are usually fine below peak FPS. Keep stress tests short (about 90 s), and change one variable at a time.

---

## Hardware

| Part | Model | Notes |
|---|---|---|
| CPU | AMD Ryzen 7 5700X3D (8C/16T, 3.0 GHz base, 4.1 GHz boost) | Multiplier locked; tuned with Curve Optimizer only |
| Board | Gigabyte B550 AORUS ELITE V2 (rev. 1.0/1.1 BIOS line, board ID `8ARNR204`), BIOS **F20c** (2026-08, AGESA 1.2.0.12) | Sensor chip ITE IT8688E; updated from F18d on 2026-10-24 |
| CPU cooler | be quiet! Dark Rock Pro 5 | Speed switch kept in **Quiet** mode on purpose |
| RAM | Corsair Vengeance LPX CMK32GX4M2E3200C16 (2×16 GB DDR4-3200 CL16) | XMP on, FCLK/UCLK 1600 at 1:1 |
| GPU | **ASRock RX 6950 XT OC Formula** (Navi 21 XTXH), VBIOS `113-EXT800377-L03` | 346 W board default; power −10…+20 %; voltage cap 1200 mV; dual BIOS switch P/Q (on **P**) |
| Monitor | MSI MAG401QR, 3440×1440 at 144 Hz, FreeSync Premium | |
| OS | Windows 10 IoT Enterprise LTSC 2021 | |

---

## Final settings (as of 2026-10-24)

### CPU and fans (BIOS)
| Setting | Value | Where |
|---|---|---|
| Curve Optimizer | **All cores, Negative, 25** | Settings → AMD Overclocking → Precision Boost Overdrive (Advanced, PBO limits Auto) |
| CPU_FAN | Input CPU, 5 points: 40 °C 30 % / 50 °C 35 % / 60 °C 40 % / 75 °C 65 % / 85 °C 100 % | Smart Fan 6 |
| SYS_FAN1 | **Temperature input: PCIEX16** (not CPU), 5 points: 45 °C 35 % / 55 °C 45 % / 65 °C 60 % / 75 °C 80 % / 80 °C 100 %; spin-up 5 s / down 10 s | Smart Fan 6 |
| Cooler switch | Quiet (≈1,200 RPM max) | Physical switch on the cooler |
| RAM | XMP Profile 1 (DDR4-3200 CL16) | Tweaker |
| CSM / Above 4G / Re-Size BAR | Disabled / Enabled / Auto | Boot; Settings → IO Ports |

Smart Fan 6 on this board has a fixed **5 points** per curve. These are the values entered after the F20c update; a BIOS update resets all of the above.
Measured with F20c: CPU fan about 530 RPM idle and 1,200 at load; case fan about 613 RPM, flat under CPU load. Setting SYS_FAN1 point 1 to 30 % brings it back to about 540 RPM.

### GPU (applied via this repo, see `profile.json`)
| ADL OD8 ID | Setting | Value | Stock |
|---|---|---|---|
| 0 | Max GPU clock | **2100 MHz** | 2634 (2629 before Adrenalin 26.11.2) |
| 37 | Voltage | **1150 mV** | 1200 |
| 9 | Power limit | **−10 %** (no effect at this cap; a safety ceiling only) | 0 |
| 15 | Zero RPM | **Off** (fans always spin) | On |
| 14 | VRAM Fast Timing | Off | Off |
| 19–28 | Fan curve (temp → speed) | **40→16 %, 55→20 %, 65→28 %, 75→40 %, 85→60 %** (flat low end: about 880 RPM idle) | 30→16, 50→24, 61→32, 72→40, 80→57 |

Adrenalin: FreeSync **on** (gear icon → Display) and Adaptive-Sync **on** in the monitor OSD. Tuning is in Custom mode and mirrors the values above.
SAM: **Enabled** since Adrenalin 26.11.2 (see the SAM section).

---

## CPU findings

All tests: Prime95 30.19 Small FFT (36–248K, in-place, 16 threads), 90 s load, HWiNFO logged every 3 s. Raw logs are in `data/cpu/`.

| Configuration | All-core effective clock | Package power | Tctl | CPU fan (load / idle) | Case fan (load) |
|---|---|---|---|---|---|
| Stock | 3,629 MHz | 105 W | 90.3 °C | 1,202 / 970 RPM | 963 RPM (fixed) |
| **CO −25** | **3,803 MHz (+4.8 %)** | 103 W | 90.2 °C | 1,201 / 538 | 622 (curve unset) |
| CO −25, case fan following CPU temp | 3,824 MHz | 105 W | 90.3 °C | 1,201 / 567 | 1,605 |
| CO −25, cooler switch on Performance | 3,868 MHz | 107 W | 89.6 °C | 1,569 / 729 | 1,621 |
| **CO −25, Quiet switch, case fan on PCIEX16** | 3,777 MHz | 103 W | 90.2 °C | 1,200 / 550 | **538 (calm)** |
| Same, after BIOS F20c (AGESA 1.2.0.12) | 3,805 MHz | 102 W | **87.6 °C** | 1,198 / 534 | 613 (calm) |

**Takeaways**
- An all-core load on the 5700X3D is **temperature-limited**: it reaches the 90 °C limit within about 20 s and the clocks settle there. PPT, TDC and EDC stay far below their limits (142 W / 95 A / 140 A).
- CO −25 gives about 5 % more sustained clock at the same heat. In games, which are capped at 4.05 GHz anyway, it shows up as **lower temperatures**.
- The cooler's Performance switch and an aggressive case fan each add only about 1 %, at a clear cost in noise. Both were rejected.
- The case fan should follow **PCIEX16**: it changes slowly and reflects GPU and case heat. Following CPU temperature made it rev on every short X3D spike.
- No WHEA errors or Prime95 errors at any point. CO −25 still needs **real-world** validation: if random reboots happen at idle or light load, step back to −20.
- RAM tuning was skipped on purpose: an X3D gains about 1–3 % at most, and unstable RAM can corrupt data.

---

## GPU findings

Load: Unigine Superposition 1.x, 3440×1440, Extreme shaders, launched directly (see *Tooling*). HWiNFO every 3 s; FPS from PresentMon over a fixed 80 s window. Raw logs are in `data/gpu/`.

### Idle power fix
At 3440×1440 at 144 Hz with FreeSync **off**, the VRAM stayed at 2,240 MHz at idle, so the card drew **44.6 W**. Turning FreeSync on (monitor OSD and Adrenalin) let the VRAM drop to 308 MHz and the card to **17.3 W**.

### Voltage and power limit (max clock at stock 2629)
| Config | Clock | Board power (TGP) | Edge / Hotspot | GPU fan |
|---|---|---|---|---|
| Stock 1200 mV, 0 % | 2,321 MHz | 284 W (pinned at limit) | 76 / 89 °C | 1,640 RPM |
| 1150 mV, 0 % | 2,392 | 284 | 76 / 89 | 1,654 |
| 1140 mV, 0 % | 2,410 | 284 | 75 / 87 | 1,640 |
| 1150 mV, −5 % | 2,367 | 270 | 71 / 83 | 1,565 |
| 1150 mV, −10 % | 2,315 | 256 | 72 / 83 | 1,585 |

- At stock the card is **always power-limited**. An undervolt therefore turns into clock speed, not lower temperature. Temperature follows *power*.
- **Fast Timing** at 1150 mV / −10 %: 39.3 → 39.4 FPS, no measurable gain in this shader-bound load. Left off.
- Previous owner settings (1125 mV, −10 %) coincided with **about 10 driver timeouts (Event 4101) in 2 months**. Forum reports put this card's undervolt floor near 1140 mV. 1150 mV leaves margin at no cost.
- A 90 s run **underestimates the heat-soaked hotspot by about 4 °C** (a 7-minute run reached 87 °C average where 90 s showed 83 °C). Comparisons between runs are still valid.

### Clock-cap sweep (1150 mV, power 0 %)
| Cap | Actual clock | Vcore | Power | FPS | 1 % low | FPS/W vs uncapped | Hotspot | Fan |
|---|---|---|---|---|---|---|---|---|
| none | 2,399 | 1.007 V | 284 W | 40.6 | 36.3 | 100 % | 86 °C | 1,620 |
| 2300 | 2,221 | 0.909 | 217 | 37.2 | 33.1 | 120 % | 76 | 1,484 |
| **2100** | **2,023** | **0.824** | **173** | **34.1** | 30.2 | **138 %** | **72** | **1,222** |
| 1900 | 1,840 | 0.820 | 164 | 31.9 | 28.3 | 136 % | 71 | 1,120 |
| 1700 | 1,651 | 0.823 | 154 | 28.8 | 25.5 | 131 % | 70 | 1,056 |

**Model** (`bench/sweetspot.py`, fits within about 2 % on power and 0.3 FPS):
`P = 39.9 W + k·f·V(f)²`, where `V(f)` follows the measured curve above about 2,018 MHz and has a **0.822 V floor** below it. FPS = 3.24 + 15.4 per GHz.

- Peak efficiency is at **about 2,017 MHz actual (cap about 2,100)**, exactly at the voltage-floor knee.
- Below the knee an extra FPS costs about **4.3 W**. Above it, 14 W, rising to **25 W** near the maximum: the last 15 % of performance costs about 60 % more power.
- Within 1 % of peak efficiency: 1,875–2,033 MHz actual. 2100 is the top of that plateau.
- At the cap the card sits at the voltage floor, so **lowering the mV slider further gains nothing** at 2100. A lower slider would only move the knee up, which allows a higher cap at the same efficiency.

---

## Tooling in this repo

```
od8.ps1           Read and write AMD Overdrive8 settings through ADL (atiadlxx.dll)
apply.ps1         Apply profile.json, verify, and retry 3 times (Adrenalin may reset after a driver recovery)
profile.json      Desired GPU settings, keyed by OD8 feature ID
apply-hidden.vbs  Runs apply.ps1 with a 15 s delay and no console window (used by the task)
task/             Scheduled task XML and install-task.ps1
bench/            Measurement scripts (see below)
data/             Raw CSV logs of every run cited above
```

### Using it
```powershell
.\od8.ps1                          # read current settings, defaults and ranges
.\od8.ps1 -Set @{0=2100; 37=1150}  # write specific IDs (range-checked, then read back)
# or edit profile.json, then:
.\apply.ps1
```
Changes are visible in Adrenalin (Tuning → Custom) and **survive normal reboots**: Adrenalin persists the live driver values. They do **not** survive an unclean shutdown: after a power loss (2026-11-11 outage) Adrenalin restored every value to stock, which went unnoticed until 2026-11-17. The logon trigger below now covers this.
Adrenalin's Tuning page does **not** refresh after `apply.ps1`, not even when the app is restarted; it shows the applied values only after a reboot. Don't press Apply there in the meantime: it writes every section at once, and sections whose toggle is off (power, fan) go back to stock.

### After a driver update
A driver install resets tuning to stock, like a power loss does. Seen with 26.11.2 (installed 2026-11-17): every profile value was back at stock after the next reboot, and the logon task re-applied it. Adrenalin's Tuning page then shows "Default" until the following reboot; leave it alone. Check:
1. `.\od8.ps1`: current values match `profile.json` (or check `apply.log` for "OK - settings match profile").
2. Adrenalin → gear icon → Display: **FreeSync on**. 26.11.2 came up as "Not Supported" and only offered the toggle again after Adaptive-Sync was switched on in the monitor OSD. Symptom when off: idle VRAM stuck near 2,240 MHz and about 40–45 W board power instead of about 300 MHz and 13–17 W.
3. Adrenalin → Performance → Tuning: **SAM "Enabled"**.

### Crash recovery
Scheduled task `\GpuTune\ReapplyAfterDriverCrash` triggers on **System log, source `Display`, Event ID 4101** (driver recovered) and **at logon** (+30 s delay; a no-op when the settings already match). It runs `apply-hidden.vbs`, which waits 15 s and then re-applies and verifies at 0 / +30 / +60 s. Install it with `task\install-task.ps1` from an elevated shell. The paths assume `C:\Tools\GpuTune`.

Caveat: if a value is genuinely unstable, the task re-applies the same unstable value. If timeouts repeat, raise ID 37 by 10 mV in `profile.json`.

### ADL Overdrive8 notes (RX 6950 XT, Adrenalin 26.10.1; unchanged on 26.11.2)
- The `*_SettingX2_Get` variants return **−9 (ADL_ERR_NULL_POINTER)** on this driver. Use the legacy fixed-size `ADL2_Overdrive8_Init_Setting_Get` / `Current_Setting_Get` / `Setting_Set` with **count = 73**.
- Struct layouts: `ADLOD8SingleInitSetting = {featureID, min, max, default}` (16 bytes); `ADLOD8SingleSetSetting = {value, requested, reset}` (12 bytes). Use adapter index 0.
- RDNA2 ID mapping, verified against Adrenalin: **0 = max clock, 1 = min clock**, 8 = VRAM max, 9 = power %, 14 = Fast Timing, 15 = Zero RPM, 19–28 = fan curve (temp/speed pairs, 5 points, speed min 16 %), **37 = voltage (mV, 900–1200)**. IDs 35 and 36 are unknown (fixed 55, and 0–3).
- Adrenalin stores its own copy in the driver registry key, value `PP_CNEscapeInput` (undocumented blob). Don't edit it; use ADL.
- PowerShell pitfall: a list containing only feature ID `0` counts as false. Check `.Count`, not `-not $list`. This bug once silently skipped applying the clock cap.

### bench/
| Script | Purpose |
|---|---|
| `baseline.ps1` | Logs HWiNFO sensors (idle → load → cooldown) to CSV and prints min/avg/max. `-Gpu` switches to the GPU column set; `-Prime95 <exe>` or `-LoadExe/-LoadArgs` starts the load |
| `gpurun.ps1 -Name x` | One GPU run: apply profile, start PresentMon, run Superposition (silent), summarise sensors and FPS |
| `sweep.ps1 -Caps ...` | Runs gpurun once per max-clock value, tabulates, then **restores** the original profile |
| `sweetspot.py <points.csv>` | Fits the power/voltage/FPS model and reports the efficiency optimum |
| `od8_probe.ps1` | Diagnostic: tries the ADL call variants on every adapter index |

**Sensor source:** HWiNFO64 "Report value in Gadget" publishes to `HKCU\Software\HWiNFO64\VSB` (`Label<n>`, `Value<n>`, `ValueRaw<n>`). Per-sensor flags live in `HKCU\Software\HWiNFO64\Sensors\<group>\<Type><n>` with `InVSB=1`, `VSBidx=<n>`, and must be edited only while HWiNFO is **closed**, because it rewrites them on exit. Group IDs on this machine: `F0000300_0` CPU, `F0000501_0` CPU Enhanced, `F0008688_0` ITE board, `E0001800_0` GPU. HWiNFO renumbers sensors on start, so match on labels, not indices.

**Prime95:** `prime95.exe -t` with `prime.txt` containing `StressTester=1`, `UsePrimenet=0`, `MinTortureFFT=36`, `MaxTortureFFT=248`, `TortureMem=0`.

**Superposition:** the stress-test loop is a paid (Advanced) feature, and `superposition_cli.exe` prints nothing. Instead, launch `bin\superposition.exe` directly:
```
-project_name "Superposition" -video_mode -1 -sound_app null -console_command "world_load superposition/superposition"
-extern_plugin "GPUMonitor" -video_app direct3d11 -video_fullscreen 1 -video_width 3440 -video_height 1440
-shaders_quality 3 -textures_quality 2 -mode 0 -preset 0 -batch 1
```
It loads in about 15 s (red and black splash), then renders indefinitely; it never exits on its own, and `-log_frames` writes nothing. Keep `-sound_app null`. **Alt-tabbing pauses rendering** and invalidates a run.

**PresentMon 2.6.0** (Intel-signed console exe): `--process_name superposition.exe --v1_metrics --delay 35 --timed 80 --terminate_after_timed`, then compute FPS from `MsBetweenPresents`.

---

## Smart Access Memory (Resizable BAR): enabled since Adrenalin 26.11.2
**Status (2026-11-20):** after updating to Adrenalin 26.11.2, Adrenalin shows SAM **"Enabled"** and `KMD_RebarControlMode` stays at **1** across reboots. The Windows 10 bug described below is fixed for this machine; nothing was changed in the BIOS or registry. The rest of this section is the history from 26.10.1.

**Verified with GPU-Z 2.71 (Advanced tab → "PCIe Resizable BAR"):** Enabled, all 8 requirements Yes, **BAR0 = 16,384 MB**, BAR1 = 256 MB.
**But Adrenalin 26.10.1 has a known issue:** *"AMD Smart Access Memory may become disabled after driver installation on Windows® 10 systems."* (official release notes, no workaround). That is why Adrenalin shows SAM "Disabled" and the driver resets `KMD_RebarControlMode` to 0.
Ruled out (2026-10-24): many reboots after the BIOS side was ready; HAGS is off (`HwSchMode` not set, Win10 default); Adrenalin offers **no** SAM toggle, only a fixed "Disabled" label; setting `KMD_RebarControlMode=1` is reverted by the driver at boot.
**The bug is listed in AMD's notes since 26.8.1** (reported since 26.7.1) and in 26.9.1, 26.9.2 and 26.10.1, so rolling back to 26.9.1 does **not** help (only 26.6.x or older might).
FSR 4.1 is not a reason to stay: none of the owner's games (Dota 2 = FSR 1, Manor Lords = FSR 3.0, Titan Quest 2 = FSR 3 with poor results, PoE 1/2 and Over the Hill unconfirmed) has confirmed FSR 3.1.
**Decision (2026-10-24): wait for a driver that fixes it.** That driver was 26.11.2. Keep checking SAM status after each driver update in case the bug comes back.
BIOS settings: CSM Disabled, Above 4G Decoding Enabled, Re-Size BAR **Auto** (Gigabyte offers only Disabled/Auto; Auto is "on").

**Pitfalls (cost a lot of time, don't repeat them):**
- **Do not check ReBAR via WMI** (`Win32_PNPAllocatedResource` / `Win32_DeviceMemoryAddress`). It omits the 16 GB range entirely and only lists the 256 MB BAR, so it always looks "off". Use GPU-Z.
- **Under 26.10.1, Adrenalin showed SAM "Disabled"**, and the driver value `KMD_RebarControlMode` (driver class key `...\{4d36e968-...}\0000`) is reset to 0 by the driver at boot even if set to 1. That is the driver's own switch; with the BIOS already resizing the BAR it is not needed. An Adrenalin factory reset or DDU reinstall may sync the display (optional; afterwards run `apply.ps1`). A backup of the driver key is at `C:\Tools\amd_gpu_driverkey_backup_2026-10-24.reg`.
- It is unclear whether ReBAR became active with the first BIOS change or only with F20c, because the WMI check was misleading the whole time.

## BIOS update procedure used (no USB stick)
Download the zip from Gigabyte's rev. 1.0/1.1 support page (the site blocks scripted downloads; download it in a browser). Verify that the image contains `B550 AORUS ELITE V2` and `8ARNR204`, and that it is exactly 32 MiB. Copy it to the root of the **EFI system partition** (FAT32, `mountvol X: /S`), flash with Q-Flash from that partition, then delete the file again. Afterwards re-enter every BIOS setting above and re-check CO with Prime95.

## Open items
- Validate CO −25 (CPU) and 1150 mV / 2100 MHz (GPU) over days of normal use. Check `Get-WinEvent` for WHEA-Logger events and Display 4101 events.
- Optional: the GPU fan minimum is 16 % (about 850–880 RPM) via ADL. Going lower would need MorePowerTool.
- Not yet measured: FSR 4.1 (available on RX 6000 since Adrenalin 26.10.1) together with a 141 FPS cap (Radeon Chill), in a real game.
- Optional: an FPS cap just below 144 (Radeon Chill or RTSS) saves further power in light games.
