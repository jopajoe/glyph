#!/bin/sh
# Загрузка GPU для бара, раз в 2 с, строкой CSV в формате nvidia-smi:
#   util, memUtil, memUsedMiB, memTotalMiB, temp, power, powerLimit, clockMHz, fan%, name
# NVIDIA — через nvidia-smi; AMD — из sysfs (amdgpu). Нет поддерживаемой карты — выходит, кнопка GPU прячется.
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
    exec nvidia-smi --query-gpu=utilization.gpu,utilization.memory,memory.used,memory.total,temperature.gpu,power.draw,power.limit,clocks.gr,fan.speed,name \
        --format=csv,noheader,nounits -l 2
fi
d=
for c in /sys/class/drm/card*/device; do [ -r "$c/gpu_busy_percent" ] && { d=$c; break; }; done
[ -n "$d" ] || exit 1
rd() { cat "$1" 2>/dev/null || echo "$2"; }
hw=$(ls -d "$d"/hwmon/hwmon* 2>/dev/null | head -n1)
name=$(rd "$d/product_name" "")
[ -n "$name" ] || name=$(lspci -s "$(basename "$(readlink -f "$d")")" 2>/dev/null | sed 's/^[^:]*: *//; s/^[^:]*: *//')
[ -n "$name" ] || name="AMD GPU"
while :; do
    u=$(rd "$d/gpu_busy_percent" 0); mu=$(rd "$d/mem_busy_percent" "")
    vu=$(( $(rd "$d/mem_info_vram_used" 0) / 1048576 )); vt=$(( $(rd "$d/mem_info_vram_total" 0) / 1048576 ))
    t= p= pl= fan=
    if [ -n "$hw" ]; then
        t=$(( $(rd "$hw/temp1_input" 0) / 1000 ))
        pw=$(rd "$hw/power1_average" "$(rd "$hw/power1_input" "")"); [ -n "$pw" ] && p=$(( pw / 1000000 ))
        cap=$(rd "$hw/power1_cap" ""); [ -n "$cap" ] && pl=$(( cap / 1000000 ))
        pwm=$(rd "$hw/pwm1" ""); [ -n "$pwm" ] && fan=$(( pwm * 100 / 255 ))
    fi
    clk=$(sed -n 's/^[0-9]*: *\([0-9]*\)Mhz *\*$/\1/p' "$d/pp_dpm_sclk" 2>/dev/null | head -n1)
    echo "$u, $mu, $vu, $vt, $t, $p, $pl, $clk, $fan, $name"
    sleep 2
done
