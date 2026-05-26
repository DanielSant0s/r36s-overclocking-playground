# R36S Overclock Playground

Overclocked Device Tree for the **R36S handheld** (Rockchip RK3326 / PX30,
Cortex-A35 quad-core, Mali-T820 MP1).

**Base firmware:** [DarkOS-RE](https://github.com/chris230001/DarkOS-RE) DTB for
**R36S V12 Panel 0** (`model = "R36S-V12 2023-08-18 Panel 0"`).

The reference file `rk3326-rg351mp-linux.dts` in this repo is a decompiled copy
of that DarkOS-RE base. All OC changes are applied on top of it in
`rk3326-rg351mp-linux_oc.dts`.

> **Panel compatibility:** this DTB is for **V12 Panel 0** only. Other R36S
> revisions (Panel 1, different display batches, RG351MP variants) may use
> different pin/timing nodes — do not flash blindly; verify
> `cat /proc/device-tree/model` matches first.

The OC build is loaded at boot via `boot.ini`:

```
load mmc 1:1 ${dtb_loadaddr} rk3326-rg351mp-linux-oc.dtb
```

> **Hardware assumption:** tuned for a unit modded with a **large heatsink and
> an active 4 mm blower**. Without active cooling, revert the thermal trip
> values (see [Thermal zone](#thermal-zone--relaxed-for-active-cooling)).

---

## Files

| File | Purpose |
|---|---|
| `rk3326-rg351mp-linux.dts` | DarkOS-RE base DTS for V12 Panel 0 (reference / backup) |
| `rk3326-rg351mp-linux_oc.dts` | OC DTS — edit this |
| `rk3326-rg351mp-linux-oc.dtb` | Compiled OC DTB to flash to the boot partition |
| `boot.ini` | DarkOS-RE U-Boot config — points at the OC DTB by filename |
| `diagnose_cpu_oc.sh` | Helper script used during CPU OC diagnosis |

Compile after editing the DTS:

```bash
dtc -I dts -O dtb -o rk3326-rg351mp-linux-oc.dtb rk3326-rg351mp-linux_oc.dts
```

(Warnings inherited from the decompiled base DTS are harmless.)

---

## Final shipped configuration

**DTB MD5:** `97b7bcf09c65ed92d186ffa04248fef5`

| Domain | DarkOS-RE base | Final OC | Gain | Voltage (L1 bin) |
|---|---|---|---|---|
| **CPU** | 1,512 MHz | 1,512 MHz | — | 1.35 V |
| **GPU** | 520 MHz | **750 MHz** | **+44.2 %** | 1.30 V |
| **DDR** | 786 MHz | **1,008 MHz** | **+28.2 %** | 1.20 V |

| Setting | DarkOS-RE base | OC |
|---|---|---|
| Thermal passive trip | 70 °C | **80 °C** |
| Thermal throttle trip | 85 °C | **90 °C** |
| Thermal critical | 115 °C | 115 °C |
| `sustainable-power` | 750 mW | **1500 mW** |
| Cooling maps | CPU + GPU | CPU + GPU + **DMC** |
| `vdd_logic` max (GPU + DMC rail) | 1.15 V | **1.325 V** |
| `vdd_arm` max (CPU rail) | 1.35 V | 1.50 V (headroom only; CPU stays at stock) |

Validated on the test unit: **64 °C peak** during sustained PSP gameplay at
750 MHz GPU / 1008 MHz DDR.

### What this gives you in practice

- **PSP / N64 / Dreamcast / Saturn (3D):** noticeable FPS uplift — GPU and DDR
  can be the bottleneck on RK3326 for these systems.
- **PS1 / SNES / GBA / MD / NES / 2D arcade:** essentially no change.
- **EmulationStation / menus:** snappier thanks to DDR bandwidth.
- **Battery life:** ~10–15 % lower under heavy 3D load; negligible at idle.

---

## CPU overclock — abandoned

The DTS still contains an `opp-1608000000` entry and raised `vdd_arm` caps, but
**CPU OC is not active on the test unit** and should not be re-enabled without
understanding the failure modes below.

### Why "just add an OPP" does not work on RK3326

Rockchip's `rockchip-cpufreq` driver applies **four independent filters**:

1. PMIC regulator `vdd_arm` ceiling (DCDC_REG2)
2. Global `rockchip,max-volt` on the CPU OPP table
3. Per-OPP `max` in the `<min typ max>` voltage triplet
4. **Bin-scaling formula** (the hidden trap):

```
scale_rate = pvtm_freq + (max_opp − pvtm_freq) × (1000 − bin_scale) / 1000
scale_rate = floor_to_nearest_available_opp(scale_rate)
```

With stock `bin_scale = 13` (1.3 %) for bin 0 and `pvtm_freq = 408 MHz`, adding
1608 MHz yields `scale_rate = 1587 MHz` → floored to **1512 MHz**. The new OPP
never appears in `scaling_available_frequencies`.

Setting `rockchip,bin-scaling-sel = <0x00 0x00 ...>` (zero bin_scale for bin 0)
does unlock the OPP, but on this unit (`performance=0`, `leakage=12`,
`pvtm-volt-sel=1`) the silicon was unstable above 1512 MHz regardless of
voltage.

### CPU OC attempts on this unit (all failed)

| Attempt | Result |
|---|---|
| OPP 1608 only (stock bin_scale) | Filtered — `avs scale_rate=1512000000` |
| Raised `max-volt` to 1.45 / 1.50 V | Still filtered by bin-scaling |
| `bin_scale=0` + 1608 @ 1.40 V | Boot hang or emustation freeze |
| `bin_scale=0` + 1704 phantom OPP | Boot OK, freeze at emustation (1704 selected) |
| `avs-scale=16` + `bin_scale=0` | Boot brick |
| `bin_scale=0` + 1560 + 1608 @ 1.475 V, cap 1.55 V | Hung before ArkOS loading text |

**Verdict:** bin-0 silicon on this R36S cannot reliably run above 1512 MHz.
Chips with `performance` fuse 1, 2, or 3 may unlock 1608 MHz by setting
`rockchip,bin-scaling-sel = <0x00 0x00 0x01 0x0d>` — but test incrementally.

---

## Detailed DTB changes (active)

All edits are in `rk3326-rg351mp-linux_oc.dts`.

### GPU — OPPs up to 750 MHz

The Mali-T820 driver runs with **`avs=0`** — no AVS or bin-scaling filter.
New OPPs appear in `available_frequencies` directly once added to the table.

| OPP | Frequency | Voltage (L1) |
|---|---|---|
| base max | 520 MHz | 1.15 V |
| `opp-560000000` | 560 MHz | 1.175 V |
| `opp-600000000` | 600 MHz | 1.20 V |
| `opp-640000000` | 640 MHz | 1.225 V |
| `opp-700000000` | 700 MHz | 1.275 V |
| `opp-750000000` | **750 MHz** | **1.30 V** |

Regulator and table caps raised on `vdd_logic` (DCDC_REG1), shared with DMC:

```
DCDC_REG1 (vdd_logic):
  base:   1.15 V (0x118c30)
  final:  1.325 V (0x143e68)

gpu-opp-table rockchip,max-volt:
  base:   1.175 V
  final:  1.325 V (0x143e68)
```

### DDR / DMC — OPPs up to 1008 MHz

RK3326 emulation is bandwidth-bound; DDR clock has the largest impact on heavy
3D frame times after GPU.

| OPP | Frequency | Voltage (L1) |
|---|---|---|
| base max | 786 MHz | 1.10 V |
| `opp-850000000` | 850 MHz | 1.125 V |
| `opp-928000000` | 928 MHz | 1.175 V |
| `opp-1008000000` | **1008 MHz** | **1.20 V** |

```
dmc-opp-table rockchip,max-volt:
  base:   1.15 V
  final:  1.225 V (0x12b128)

system-status-freq (PERF / VIDEO flags):
  base:   666 MHz (0xa2990 kHz)
  final:  1008 MHz (0xf6180 kHz)
```

Without updating `system-status-freq`, devfreq keeps DDR at 666 MHz during
gaming even with higher OPPs present — defeating the OC.

> **DDR timing warning:** the `ddr_timing` block (~290 lines) is **unchanged
> from the DarkOS-RE base**. 1008 MHz works on this unit via natural timing
> margin. If you see random freezes or `memtester` failures, roll back DDR to
> 928 MHz (`0xe2900` in `system-status-freq`) or 850 MHz (`0xcf850`).

### Thermal zone — relaxed for active cooling

```
soc-thermal {
  sustainable-power:  750 mW → 1500 mW
  trip-point-0:       70 °C → 80 °C  (passive polling)
  trip-point-1:       85 °C → 90 °C  (active throttle)
  soc-crit:           115 °C (unchanged)
  cooling-maps:       + DMC (contribution 0x400)
}
```

Revert these values if running without active cooling.

---

## Installation (DarkOS-RE)

1. **Back up the current DTB** from the boot partition before overwriting.
   Keep the original DarkOS-RE `rk3326-rg351mp-linux.dtb` (or whatever filename
   was there) as a fallback.

2. Copy `rk3326-rg351mp-linux-oc.dtb` to the **boot partition** (FAT32, first
   partition on the SD card).

3. Edit `boot.ini` on the same partition so U-Boot loads the OC file:

   ```
   load mmc 1:1 ${dtb_loadaddr} rk3326-rg351mp-linux-oc.dtb
   booti ${loadaddr} ${initrd_loadaddr} ${dtb_loadaddr}
   ```

   A copy of the working `boot.ini` from this project is included in the repo.

4. Reboot.

If the system fails to boot, restore the original DarkOS-RE DTB and revert
`boot.ini` to load that filename instead.

> **Other CFWs (ArkOS, JELOS, Batocera):** this OC was developed and tested on
> DarkOS-RE for V12 Panel 0. Other firmwares may use different DTB paths,
> filenames, or panel nodes. Porting requires starting from *that* firmware's
> base DTB, not blindly copying this `.dtb`.

---

## Verifying after boot

```bash
# Confirm panel + DTB
cat /proc/device-tree/model
# Expected: R36S-V12 2023-08-18 Panel 0

md5sum /boot/rk3326-rg351mp-linux-oc.dtb
# Expected: 97b7bcf09c65ed92d186ffa04248fef5

# CPU (should NOT include 1608000 on bin-0 units)
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_frequencies

# GPU (should include 750000000)
cat /sys/class/devfreq/ff400000.gpu/available_frequencies

# DDR (should include ~1008000000)
cat /sys/class/devfreq/dmc/available_frequencies

# Thermal trips (expect 80000 90000 115000)
cat /sys/class/thermal/thermal_zone0/trip_point_*_temp

# Regulators
for d in /sys/class/regulator/regulator.*; do
  n=$(cat "$d/name" 2>/dev/null)
  case "$n" in vdd_arm|vdd_logic)
    echo "$n  max=$(cat $d/max_microvolts) cur=$(cat $d/microvolts)"
  ;; esac
done

# Live monitor under load
watch -n1 'echo "Temp: $(cat /sys/class/thermal/thermal_zone0/temp) mC"; \
           echo "CPU:  $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq) kHz"; \
           echo "GPU:  $(cat /sys/class/devfreq/ff400000.gpu/cur_freq) Hz"; \
           echo "DMC:  $(cat /sys/class/devfreq/dmc/cur_freq) Hz"'
```

---

## Stress testing

Run after any DTB change:

```bash
# 1. DDR integrity (mandatory after DDR OC changes)
echo performance | sudo tee /sys/class/devfreq/dmc/governor
sudo memtester 512M 3

# 2. GPU stability — force max and run a heavy 3D game (PSP/N64) for 10+ min
echo performance | sudo tee /sys/class/devfreq/ff400000.gpu/governor

# 3. Check dmesg for GPU resets
sudo dmesg | grep -iE 'mali|gpu|soft-reset|error'
```

If `memtester` reports **FAILURE**, roll back DDR immediately.

---

## Voltage / frequency reference

| Voltage | Hex (µV) | | Frequency | Hex (Hz) | kHz (system-status-freq) |
|---|---|---|---|---|---|
| 1.15 V | `0x118c30` | | 520 MHz | `0x1efe9200` | |
| 1.20 V | `0x124f80` | | 666 MHz | `0x27b25a80` | `0xa2990` |
| 1.275 V | `0x137478` | | 750 MHz | `0x2cb41780` | |
| 1.30 V | `0x13d620` | | 786 MHz | `0x2ed96880` | `0xbfd80` |
| 1.325 V | `0x143e68` | | 850 MHz | `0x329e8cc0` | `0xcf850` |
| 1.35 V | `0x149970` | | 928 MHz | `0x37502800` | `0xe2900` |
| 1.50 V | `0x16e360` | | 1008 MHz | `0x3c14dc00` | `0xf6180` |
| | | | 1512 MHz | `0x5a1f4a00` | |
| | | | 1608 MHz | `0x5fd82200` | |

Temperature values in the DTS are milli-Celsius (`0x13880` = 80 °C).

---

## Risks and caveats

- **DDR timings not retuned.** Random freezes or save corruption at 1008 MHz
  mean rolling back DDR, not GPU.
- **GPU OC is low-risk** compared to CPU (`avs=0`, no bin-scaling). Worst case
  is a GPU soft-reset or graphical glitches — rarely a boot failure.
- **CPU OC on bin-0 silicon:** do not re-enable without reading the failure
  table above. Multiple boot hangs were observed.
- **Long-term voltage stress.** Sustained 1.30 V on `vdd_logic` and 1.20 V on
  DDR is manageable with active cooling over normal handheld use, but it is
  not free in terms of power draw and long-term wear.
- **Active cooling required.** Thermal trips were raised assuming heatsink +
  blower. Without them, revert trips to 70 / 85 °C and `sustainable-power`
  to 750 mW.

---

## Project history

Based on the **DarkOS-RE** device tree for **R36S V12 Panel 0**
(`rockchip,rk3326-odroidgo3-linux`, model string above). OC changes were
layered on top of that base — not on generic factory or ArkOS stock firmware.

1. Initial OC: GPU 560 MHz, DDR 850 MHz, thermal tuning for active cooling.
2. Regulator ceilings raised (`vdd_logic`, `vdd_arm`).
3. CPU 1608 MHz OPP added — filtered by bin-scaling on bin-0 unit.
4. GPU stepped up: 600 → 640 → 700 → **750 MHz** (validated, 64 °C peak).
5. DDR stepped up: 928 → **1008 MHz** (validated with memtester + gameplay).
6. CPU OC abandoned after six failed approaches on bin-0 silicon.

**Final setup:** ship GPU 750 MHz + DDR 1008 MHz + CPU stock 1512 MHz.
