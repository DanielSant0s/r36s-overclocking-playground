#!/bin/sh
echo "=== dmesg: cpufreq / opp / rockchip / pvtm / avs ==="
sudo dmesg | grep -iE 'cpufreq|opp|rockchip|pvtm|avs|armclk|apll' | head -60

echo
echo "=== cpu_leakage / performance bin (nvmem) ==="
for f in /sys/bus/nvmem/devices/*/nvmem; do
    echo "-- $f"
    sudo hexdump -C "$f" 2>/dev/null | head -3
done

echo
echo "=== vdd_arm regulator state ==="
for d in /sys/class/regulator/regulator.*; do
    name=$(cat "$d/name" 2>/dev/null)
    case "$name" in
        vdd_arm|vdd_logic)
            echo "$name : $(cat "$d/microvolts") uV  (min=$(cat "$d/min_microvolts") max=$(cat "$d/max_microvolts"))"
            ;;
    esac
done

echo
echo "=== armclk current rate ==="
cat /sys/kernel/debug/clk/clk_summary 2>/dev/null | grep -E 'armclk|apll' | head -10

echo
echo "=== cpufreq stats ==="
cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq
