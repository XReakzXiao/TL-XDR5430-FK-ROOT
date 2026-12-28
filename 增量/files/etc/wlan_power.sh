#!/bin/sh
# Live transmit power helper for the "信号强度调节" plugin page.
POWER_FILE=/etc/wlan_power_manual

read_dbm() {
    /usr/sbin/iwconfig "$1" 2>/dev/null \
        | /bin/sed -n 's/.*Tx-Power[=:][ ]*\([0-9][0-9]*\) dBm.*/\1/p' \
        | /usr/bin/head -n 1
}

apply_dbm() {
    dbm="$1"
    /usr/sbin/iwconfig ath0 txpower "${dbm}dBm" >/dev/null 2>&1
    /usr/sbin/iwconfig ath1 txpower "${dbm}dBm" >/dev/null 2>&1
}

manual_fields() {
    manual=false
    target=0
    req=0
    if [ -f "$POWER_FILE" ]; then
        set -- $(/bin/cat "$POWER_FILE" 2>/dev/null)
        target="$1"
        req="$2"
        case "$target" in
            ''|*[!0-9]*) target="" ;;
        esac
        if [ -n "$target" ] && { [ "$target" -lt 24 ] || [ "$target" -gt 30 ]; }; then
            target=""
        fi
        case "$req" in
            ''|*[!0-9]*) req="" ;;
        esac
        if [ -n "$target" ] && [ -n "$req" ]; then
            manual=true
        else
            target=0
            req=0
        fi
    fi
}

case "$1" in
state)
    manual_fields
    if [ "$manual" = true ]; then
        printf '{"ok":true,"manual":true,"target_dbm":%s,"requested":%s}\n' "$target" "$req"
    else
        printf '{"ok":true,"manual":false,"target_dbm":0,"requested":0}\n'
    fi
    ;;
read)
    d24="$(read_dbm ath0)"
    d5="$(read_dbm ath1)"
    [ -n "$d24" ] || d24=0
    [ -n "$d5" ] || d5=0
    manual_fields
    printf '{"ok":true,"dbm24":%s,"dbm5":%s,"manual":%s,"target_dbm":%s,"requested":%s}\n' \
        "$d24" "$d5" "$manual" "$target" "$req"
    ;;
set)
    set_dbm="$2"
    case "$set_dbm" in
        ''|*[!0-9]*)
            printf '{"ok":false,"error":"bad_value"}\n'
            exit 0
            ;;
    esac
    if [ "$set_dbm" -lt 24 ] || [ "$set_dbm" -gt 30 ]; then
        printf '{"ok":false,"error":"range"}\n'
        exit 0
    fi
    # 24 dBm is the router's energy-saving level; this radio/driver's
    # maximum supported setting is 30 dBm.
    target="$set_dbm"
    printf '%s %s\n' "$target" "$set_dbm" > "$POWER_FILE"
    apply_dbm "$target"
    printf '{"ok":true,"manual":true,"target_dbm":%s,"requested":%s}\n' \
        "$target" "$set_dbm"
    ;;
auto)
    dbm="$2"
    case "$dbm" in
        24|27|30) ;;
        *)
            printf '{"ok":false,"error":"bad_level"}\n'
            exit 0
            ;;
    esac
    /bin/rm -f "$POWER_FILE"
    apply_dbm "$dbm"
    printf '{"ok":true,"manual":false,"target_dbm":%s}\n' "$dbm"
    ;;
*)
    printf '{"ok":false,"error":"bad_command"}\n'
    ;;
esac
