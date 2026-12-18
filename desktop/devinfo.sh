#!/bin/sh
# Сведения о USB-устройстве: devinfo.sh DEVPATH SERIAL STORAGE(0/1) -> JSON
p="/sys$1"
speed=$(cat "$p/speed" 2>/dev/null); product=$(cat "$p/product" 2>/dev/null); manu=$(cat "$p/manufacturer" 2>/dev/null)
disk=null
if [ "$3" = 1 ]; then
    # разделы появляются чуть позже самого устройства
    for i in 1 2 3 4 5 6; do
        disk=$(lsblk -Jbo NAME,SIZE,LABEL,FSTYPE,MOUNTPOINTS,SERIAL,TRAN,TYPE 2>/dev/null | jq -c --arg s "$2" '
            [.blockdevices[] | select(.tran=="usb" and (.serial==$s or $s==""))][0] // null
            | if . == null then null else
              {size, parts: [(.children // [])[] | {label, fstype, size, mount: ((.mountpoints // []) | map(select(. != null)) | first)}]} end')
        [ "$disk" != null ] && [ -n "$disk" ] && break
        sleep 0.5
    done
fi
jq -nc --arg speed "$speed" --arg product "$product" --arg manu "$manu" --argjson disk "${disk:-null}" \
   '{speed: $speed, product: $product, manu: $manu, disk: $disk}'
