#!/bin/sh
# Read the live radio mode and channel width from the wireless driver.
# This script is executed only when the web button requests /wlan_nego.

get_bw() {
    /usr/sbin/iw dev "$1" info 2>/dev/null \
        | /bin/sed -n 's/.*width: \([0-9][0-9]*\) MHz.*/\1/p' \
        | /usr/bin/head -n 1 \
        | /usr/bin/tr -cd '0-9'
}

get_mode() {
    /usr/sbin/iwconfig "$1" 2>/dev/null \
        | /bin/sed -n 's/.*IEEE \(802\.11[^ ]*\).*/IEEE \1/p' \
        | /usr/bin/head -n 1 \
        | /usr/bin/tr -cd 'A-Za-z0-9. '
}

bw24="$(get_bw wifi0)"
bw5="$(get_bw wifi1)"
mode24="$(get_mode ath0)"
mode5="$(get_mode ath1)"

[ -n "$bw24" ] && bw24="${bw24}MHz"
[ -n "$bw5" ] && bw5="${bw5}MHz"

printf '{"ok":true,"band24":{"bw":"%s","mode":"%s"},"band5":{"bw":"%s","mode":"%s"}}\n' \
    "$bw24" "$mode24" "$bw5" "$mode5"
