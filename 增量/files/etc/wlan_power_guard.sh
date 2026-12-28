#!/bin/sh
# Re-apply the user's manual TX power if DMS or a radio restart resets it.
POWER_FILE=/etc/wlan_power_manual

while true; do
    if [ -f "$POWER_FILE" ]; then
        set -- $(/bin/cat "$POWER_FILE" 2>/dev/null)
        target="$1"
        case "$target" in
            ''|*[!0-9]*) target="" ;;
        esac
        if [ -n "$target" ] && { [ "$target" -lt 24 ] || [ "$target" -gt 30 ]; }; then
            target=""
        fi
        if [ -n "$target" ]; then
            for ifc in ath0 ath1; do
                cur=$(/usr/sbin/iwconfig "$ifc" 2>/dev/null \
                    | /bin/sed -n 's/.*Tx-Power[=:][ ]*\([0-9][0-9]*\) dBm.*/\1/p' \
                    | /usr/bin/head -n 1)
                if [ "$cur" != "$target" ]; then
                    /usr/sbin/iwconfig "$ifc" txpower "${target}dBm" >/dev/null 2>&1
                fi
            done
        fi
    fi
    sleep 5
done
